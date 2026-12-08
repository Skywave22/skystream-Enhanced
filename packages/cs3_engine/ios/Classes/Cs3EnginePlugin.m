#import "Cs3EnginePlugin.h"

#import <OpenJDKRuntime/jni.h>

// The Zero interpreter keeps Java frames on the native stack, and iOS gives GCD
// workers only 512 KB, so every JNI call runs on one of these 8 MB threads. Requests only
// pass through them (the engine answers later, see Reply), so a few are enough.
static const NSUInteger kJvmStackSize = 8 * 1024 * 1024;
static const NSUInteger kWorkerCount = 2;

static JavaVM *gVM;
static jclass gEntry;
static jmethodID gStart;
static jmethodID gSubmit;
static FlutterMethodChannel *gChannel;

// The Aniyomi engine shares this VM: its own entry class, channel and event sink.
static jclass gAniyomiEntry;
static jmethodID gAniyomiStart;
static jmethodID gAniyomiSubmit;
static FlutterMethodChannel *gAniyomiChannel;
static FlutterEventChannel *gAniyomiEventsChannel;
// FlutterEventSink is a block type, not a protocol: no id<> qualifier.
static FlutterEventSink gAniyomiSink;

// Requests the engine has not answered yet, by token.
static NSMutableDictionary<NSNumber *, void (^)(NSString *)> *gPending;
static int64_t gNextToken;

#pragma mark - JNI helpers

// UTF-16 in and out: JNI's "UTF" calls use modified UTF-8, which mangles emoji.
static jstring JStringFrom(JNIEnv *env, NSString *string) {
  NSUInteger length = string.length;
  unichar *buffer = malloc(MAX(length, 1) * sizeof(unichar));
  [string getCharacters:buffer range:NSMakeRange(0, length)];
  jstring result = (*env)->NewString(env, buffer, (jsize)length);
  free(buffer);
  return result;
}

static NSString *NSStringFrom(JNIEnv *env, jstring string) {
  if (string == NULL) return nil;
  const jchar *chars = (*env)->GetStringChars(env, string, NULL);
  NSString *result = [NSString stringWithCharacters:chars length:(NSUInteger)(*env)->GetStringLength(env, string)];
  (*env)->ReleaseStringChars(env, string, chars);
  return result;
}

static NSString *PendingExceptionMessage(JNIEnv *env) {
  jthrowable thrown = (*env)->ExceptionOccurred(env);
  if (thrown == NULL) return nil;
  (*env)->ExceptionClear(env);
  jclass throwable = (*env)->FindClass(env, "java/lang/Throwable");
  jmethodID toString = (*env)->GetMethodID(env, throwable, "toString", "()Ljava/lang/String;");
  jstring text = (jstring)(*env)->CallObjectMethod(env, thrown, toString);
  NSString *message = NSStringFrom(env, text) ?: @"unknown Java exception";
  (*env)->ExceptionClear(env);
  // Worker threads stay attached for the life of the app, so their local references add up.
  if (text) (*env)->DeleteLocalRef(env, text);
  (*env)->DeleteLocalRef(env, throwable);
  (*env)->DeleteLocalRef(env, thrown);
  return message;
}

static NSString *ErrorResponse(NSString *type, NSString *message) {
  NSDictionary *body = @{@"id" : [NSNull null], @"error" : @{@"type" : type, @"message" : message ?: @""}};
  NSData *data = [NSJSONSerialization dataWithJSONObject:body options:0 error:nil];
  return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
}

/// The Aniyomi engine answers `{"id":…,"result":…}` or `{"id":…,"error":…}`; Flutter
/// wants the value itself, or an `aniyomi` error the Dart host turns into a message.
static id AniyomiResultFromResponse(NSString *response) {
  id parsed = nil;
  if (response != nil) {
    parsed = [NSJSONSerialization JSONObjectWithData:[response dataUsingEncoding:NSUTF8StringEncoding]
                                             options:0
                                               error:nil];
  }
  if (![parsed isKindOfClass:[NSDictionary class]]) {
    return [FlutterError errorWithCode:@"aniyomi" message:@"unreadable engine response" details:response];
  }
  id error = parsed[@"error"];
  if ([error isKindOfClass:[NSDictionary class]]) {
    id type = error[@"type"];
    id message = error[@"message"];
    NSString *text = [NSString stringWithFormat:@"%@: %@",
                                       [type isKindOfClass:[NSString class]] ? type : @"error",
                                       [message isKindOfClass:[NSString class]] ? message : @"engine error"];
    return [FlutterError errorWithCode:@"aniyomi" message:text details:nil];
  }
  id result = parsed[@"result"];
  return result ?: [NSNull null];
}

#pragma mark - Events

/// EmbeddedEntry.emit: an event from the engine, on one of its own threads; Dart hears it on the channel.
static void JNICALL Emit(JNIEnv *env, jclass entry, jstring event) {
  NSString *message = NSStringFrom(env, event);
  if (message == nil) return;
  dispatch_async(dispatch_get_main_queue(), ^{
    [gChannel invokeMethod:@"event" arguments:message];
  });
}

/// AniyomiEmbeddedEntry.emit: an Aniyomi event (a JSON line) on one of its own threads;
/// Dart hears it on the events channel, as the Map its repository listens for.
static void JNICALL AniyomiEmit(JNIEnv *env, jclass entry, jstring event) {
  NSString *message = NSStringFrom(env, event);
  if (message == nil) return;
  dispatch_async(dispatch_get_main_queue(), ^{
    FlutterEventSink sink = gAniyomiSink;
    if (sink == nil) return;
    id object = [NSJSONSerialization JSONObjectWithData:[message dataUsingEncoding:NSUTF8StringEncoding]
                                               options:0
                                                 error:nil];
    if ([object isKindOfClass:[NSDictionary class]]) sink(object);
  });
}

/// EmbeddedEntry.reply: the engine's answer to a submitted request, on one of its own threads.
static void JNICALL Reply(JNIEnv *env, jclass entry, jlong token, jstring response) {
  NSString *message = NSStringFrom(env, response);
  void (^completion)(NSString *) = nil;
  @synchronized(gPending) {
    completion = gPending[@(token)];
    [gPending removeObjectForKey:@(token)];
  }
  if (completion != nil) completion(message ?: ErrorResponse(@"JavaException", @"empty response"));
}

#pragma mark - VM start-up

static NSArray<NSString *> *EngineJars(NSString *engineDir) {
  NSMutableArray<NSString *> *jars = [NSMutableArray array];
  for (NSString *name in [[NSFileManager defaultManager] contentsOfDirectoryAtPath:engineDir error:nil]) {
    if ([name hasSuffix:@".jar"]) [jars addObject:[engineDir stringByAppendingPathComponent:name]];
  }
  return [jars sortedArrayUsingSelector:@selector(compare:)];
}

/// Creates the VM on the calling (big-stack) thread and starts the engine. Returns an error message or nil.
static NSString *StartVM(NSString *engineDir, NSString *dataDir) {
  // The VM derives java.home as <OpenJDKRuntime.framework>/lib; the extra modules live beside it.
  NSString *framework = [[NSBundle mainBundle].privateFrameworksPath stringByAppendingPathComponent:@"OpenJDKRuntime.framework"];
  NSArray<NSString *> *jars = EngineJars(engineDir);
  if (jars.count == 0) return [NSString stringWithFormat:@"no engine jars in %@", engineDir];

  NSArray<NSString *> *optionStrings = @[
    [@"-Djava.class.path=" stringByAppendingString:[jars componentsJoinedByString:@":"]],
    [NSString stringWithFormat:@"-Xbootclasspath/a:%@/lib/extras/java.logging.jar:%@/lib/extras/jdk.unsupported.jar",
                               framework, framework],
    // java.logging and jdk.unsupported run from the boot class path, outside their modules.
    @"--add-exports=java.base/jdk.internal.access=ALL-UNNAMED",
    @"--add-exports=java.base/jdk.internal.misc=ALL-UNNAMED",
    @"--add-exports=java.base/jdk.internal.loader=ALL-UNNAMED",
    @"--add-exports=java.base/jdk.internal.logger=ALL-UNNAMED",
    @"--add-exports=java.base/jdk.internal.reflect=ALL-UNNAMED",
    @"--add-exports=java.base/sun.util.logging=ALL-UNNAMED",
    [@"-Djava.io.tmpdir=" stringByAppendingString:NSTemporaryDirectory()],
    [@"-Duser.home=" stringByAppendingString:dataDir],
    @"-Dfile.encoding=UTF-8",
    @"-Djava.awt.headless=true",
    @"-XX:+UseSerialGC",
    @"-Xss8m",
    @"-Xms64m",
    @"-Xmx512m",
  ];
  JavaVMOption *options = calloc(optionStrings.count, sizeof(JavaVMOption));
  for (NSUInteger i = 0; i < optionStrings.count; i++) {
    options[i].optionString = strdup(optionStrings[i].UTF8String);
  }
  JavaVMInitArgs args = {JNI_VERSION_1_8, (jint)optionStrings.count, options, JNI_FALSE};
  JNIEnv *env = NULL;
  jint created = JNI_CreateJavaVM(&gVM, (void **)&env, &args);
  for (NSUInteger i = 0; i < optionStrings.count; i++) free(options[i].optionString);
  free(options);
  if (created != JNI_OK) return [NSString stringWithFormat:@"JNI_CreateJavaVM failed (%d)", created];

  jclass entry = (*env)->FindClass(env, "dev/akash/cs3engine/jvm/EmbeddedEntry");
  if (entry == NULL) return PendingExceptionMessage(env) ?: @"EmbeddedEntry not found";
  gEntry = (*env)->NewGlobalRef(env, entry);
  gStart = (*env)->GetStaticMethodID(env, gEntry, "start", "(Ljava/lang/String;Ljava/lang/String;)V");
  gSubmit = (*env)->GetStaticMethodID(env, gEntry, "submit", "(JLjava/lang/String;)V");
  JNINativeMethod natives[] = {
      {(char *)"emit", (char *)"(Ljava/lang/String;)V", (void *)Emit},
      {(char *)"reply", (char *)"(JLjava/lang/String;)V", (void *)Reply},
  };
  if ((*env)->RegisterNatives(env, gEntry, natives, 2) != JNI_OK) {
    return PendingExceptionMessage(env) ?: @"EmbeddedEntry's native methods could not be registered";
  }

  // The Aniyomi engine's entry rides the same VM; its start() runs lazily, on
  // the first Aniyomi request, so a user who never opens one pays nothing.
  // Registration is best-effort: jars that predate the embed must not take
  // CloudStream's own engine down with them — Aniyomi calls then report the
  // mismatch (see ensureAniyomiStartedWithDataDir).
  jclass aniyomi = (*env)->FindClass(env, "dev/akash/skystream/aniyomi/jvm/AniyomiEmbeddedEntry");
  if (aniyomi == NULL) {
    (*env)->ExceptionClear(env);
  } else {
    gAniyomiEntry = (*env)->NewGlobalRef(env, aniyomi);
    gAniyomiStart = (*env)->GetStaticMethodID(env, gAniyomiEntry, "start", "(Ljava/lang/String;)V");
    gAniyomiSubmit = (*env)->GetStaticMethodID(env, gAniyomiEntry, "submit", "(JLjava/lang/String;)V");
    if (gAniyomiStart == NULL || gAniyomiSubmit == NULL) {
      (*env)->ExceptionClear(env);
      gAniyomiEntry = NULL;
    } else {
      JNINativeMethod aniyomiNatives[] = {
          {(char *)"emit", (char *)"(Ljava/lang/String;)V", (void *)AniyomiEmit},
          {(char *)"reply", (char *)"(JLjava/lang/String;)V", (void *)Reply},
      };
      if ((*env)->RegisterNatives(env, gAniyomiEntry, aniyomiNatives, 2) != JNI_OK) {
        (*env)->ExceptionClear(env);
        gAniyomiEntry = NULL;
      }
    }
  }

  (*env)->CallStaticVoidMethod(env, gEntry, gStart, JStringFrom(env, dataDir), JStringFrom(env, @"ios"));
  return PendingExceptionMessage(env);
}

#pragma mark - Worker threads

@interface Cs3JvmWorkers : NSObject
- (instancetype)initWithEngineDir:(NSString *)engineDir;
- (void)submitRequest:(NSString *)request dataDir:(NSString *)dataDir completion:(void (^)(NSString *))completion;
- (void)submitAniyomiRequest:(NSString *)request dataDir:(NSString *)dataDir completion:(void (^)(NSString *))completion;
@end

@implementation Cs3JvmWorkers {
  NSString *_engineDir;
  NSCondition *_condition;
  NSMutableArray<dispatch_block_t> *_queue;
  NSString *_startError;
  BOOL _started;
  BOOL _aniyomiStarted;
}

- (instancetype)initWithEngineDir:(NSString *)engineDir {
  if ((self = [super init])) {
    gPending = [NSMutableDictionary dictionary];
    _engineDir = engineDir;
    _condition = [[NSCondition alloc] init];
    _queue = [NSMutableArray array];
    for (NSUInteger i = 0; i < kWorkerCount; i++) {
      NSThread *thread = [[NSThread alloc] initWithTarget:self selector:@selector(runWorker) object:nil];
      thread.stackSize = kJvmStackSize;
      thread.name = [NSString stringWithFormat:@"cs3-jvm-%lu", (unsigned long)i];
      [thread start];
    }
  }
  return self;
}

- (void)runWorker {
  while (YES) {
    [_condition lock];
    while (_queue.count == 0) [_condition wait];
    dispatch_block_t job = _queue.firstObject;
    [_queue removeObjectAtIndex:0];
    [_condition unlock];
    job();
  }
}

/// One request to one of the engine entries; [aniyomi] picks AniyomiEmbeddedEntry
/// (and starts its engine first). The entry classes are read inside the job: the
/// first one creates the VM, which is what makes them exist at all.
- (void)submit:(NSString *)request
         aniyomi:(BOOL)aniyomi
        dataDir:(NSString *)dataDir
     completion:(void (^)(NSString *))completion {
  __weak Cs3JvmWorkers *weakSelf = self;
  [_condition lock];
  [_queue addObject:^{
    Cs3JvmWorkers *strongSelf = weakSelf;
    NSString *error = [strongSelf ensureStartedWithDataDir:dataDir];
    if (error == nil && aniyomi) error = [strongSelf ensureAniyomiStartedWithDataDir:dataDir];
    if (error != nil) {
      completion(ErrorResponse(@"EngineStartError", error));
      return;
    }
    // Workers stay attached once they have run a job; the creating thread already is.
    JNIEnv *jni = NULL;
    if ((*gVM)->GetEnv(gVM, (void **)&jni, JNI_VERSION_1_8) != JNI_OK) {
      (*gVM)->AttachCurrentThread(gVM, (void **)&jni, NULL);
    }
    int64_t token;
    @synchronized(gPending) {
      token = ++gNextToken;
      gPending[@(token)] = completion;
    }
    jstring jRequest = JStringFrom(jni, request);
    jclass entry = aniyomi ? gAniyomiEntry : gEntry;
    jmethodID submitMethod = aniyomi ? gAniyomiSubmit : gSubmit;
    (*jni)->CallStaticVoidMethod(jni, entry, submitMethod, (jlong)token, jRequest);
    (*jni)->DeleteLocalRef(jni, jRequest);
    NSString *exception = PendingExceptionMessage(jni);
    if (exception != nil) {
      @synchronized(gPending) {
        [gPending removeObjectForKey:@(token)];
      }
      completion(ErrorResponse(@"JavaException", exception));
    }
  }];
  [_condition signal];
  [_condition unlock];
}

- (void)submitRequest:(NSString *)request dataDir:(NSString *)dataDir completion:(void (^)(NSString *))completion {
  [self submit:request aniyomi:NO dataDir:dataDir completion:completion];
}

- (void)submitAniyomiRequest:(NSString *)request dataDir:(NSString *)dataDir completion:(void (^)(NSString *))completion {
  [self submit:request aniyomi:YES dataDir:dataDir completion:completion];
}

/// The first job to arrive creates the VM on its own (big-stack) worker thread.
- (NSString *)ensureStartedWithDataDir:(NSString *)dataDir {
  @synchronized(self) {
    if (!_started) {
      [[NSFileManager defaultManager] createDirectoryAtPath:dataDir withIntermediateDirectories:YES attributes:nil error:nil];
      _startError = StartVM(_engineDir, dataDir);
      _started = YES;
    }
    return _startError;
  }
}

/// The first Aniyomi request starts its engine, on this worker: same data
/// directory as the CloudStream engine, so both stand-ins share one root.
- (NSString *)ensureAniyomiStartedWithDataDir:(NSString *)dataDir {
  @synchronized(self) {
    if (gAniyomiEntry == NULL) {
      return @"the engine jars predate the Aniyomi embed (rebuild with tool/build_engine.sh)";
    }
    if (!_aniyomiStarted) {
      JNIEnv *jni = NULL;
      if ((*gVM)->GetEnv(gVM, (void **)&jni, JNI_VERSION_1_8) != JNI_OK) {
        (*gVM)->AttachCurrentThread(gVM, (void **)&jni, NULL);
      }
      jstring jDataDir = JStringFrom(jni, dataDir);
      (*jni)->CallStaticVoidMethod(jni, gAniyomiEntry, gAniyomiStart, jDataDir);
      (*jni)->DeleteLocalRef(jni, jDataDir);
      NSString *exception = PendingExceptionMessage(jni);
      if (exception != nil) return exception;
      _aniyomiStarted = YES;
    }
    return nil;
  }
}
@end

#pragma mark - Aniyomi events

/// The Dart host listens on `dev.akash.skystream/aniyomi/events`; the sink only
/// exists while somebody is listening.
@interface AniyomiEventStreamHandler : NSObject <FlutterStreamHandler>
@end

@implementation AniyomiEventStreamHandler
- (FlutterError *)onListenWithArguments:(id)arguments eventSink:(FlutterEventSink)events {
  gAniyomiSink = events;
  return nil;
}
- (FlutterError *)onCancelWithArguments:(id)arguments {
  gAniyomiSink = nil;
  return nil;
}
@end

#pragma mark - Plugin

@implementation Cs3EnginePlugin {
  NSString *_engineDir;
  Cs3JvmWorkers *_workers;
}

+ (void)registerWithRegistrar:(NSObject<FlutterPluginRegistrar> *)registrar {
  FlutterMethodChannel *channel = [FlutterMethodChannel methodChannelWithName:@"cs3_engine"
                                                              binaryMessenger:[registrar messenger]];
  gChannel = channel;
  Cs3EnginePlugin *instance = [[Cs3EnginePlugin alloc] init];
  // Engine jars are this package's Flutter assets.
  NSString *key = [registrar lookupKeyForAsset:@"assets/engine" fromPackage:@"cs3_engine"];
  instance->_engineDir = [[NSBundle mainBundle] pathForResource:key ofType:nil];
  [registrar addMethodCallDelegate:instance channel:channel];

  // The Aniyomi engine rides the same VM; the channel name and shapes match
  // AniyomiEngineChannel.kt on Android, so Dart's IosAniyomiEngineHost speaks
  // one contract everywhere.
  gAniyomiChannel = [FlutterMethodChannel methodChannelWithName:@"dev.akash.skystream/aniyomi"
                                                 binaryMessenger:[registrar messenger]];
  [registrar addMethodCallDelegate:instance channel:gAniyomiChannel];
  gAniyomiEventsChannel = [FlutterEventChannel eventChannelWithName:@"dev.akash.skystream/aniyomi/events"
                                                    binaryMessenger:[registrar messenger]];
  [gAniyomiEventsChannel setStreamHandler:[[AniyomiEventStreamHandler alloc] init]];
}

- (void)handleMethodCall:(FlutterMethodCall *)call result:(FlutterResult)result {
  if (![call.method isEqualToString:@"call"]) {
    [self handleAniyomiCall:call result:result];
    return;
  }
  // Threads, and then the VM, only once the app uses the engine: registration starts nothing.
  if (_workers == nil) _workers = [[Cs3JvmWorkers alloc] initWithEngineDir:_engineDir];
  [_workers submitRequest:call.arguments[@"request"]
                  dataDir:call.arguments[@"dataDir"]
               completion:^(NSString *response) {
                 dispatch_async(dispatch_get_main_queue(), ^{
                   result(response);
                 });
               }];
}

/// Aniyomi's verbs — loadJar, listProviders, uiAction, download, … — each become
/// one engine request; the data dir rides along (it is how the native side knows
/// where to root the engine, exactly as the CloudStream channel does).
- (void)handleAniyomiCall:(FlutterMethodCall *)call result:(FlutterResult)result {
  if (![call.arguments isKindOfClass:[NSDictionary class]]) {
    result([FlutterError errorWithCode:@"BadArguments" message:@"arguments must be a map" details:nil]);
    return;
  }
  NSString *dataDir = call.arguments[@"dataDir"];
  if (![dataDir isKindOfClass:[NSString class]] || dataDir.length == 0) {
    result([FlutterError errorWithCode:@"BadArguments" message:@"dataDir missing" details:nil]);
    return;
  }
  NSMutableDictionary *params = [call.arguments mutableCopy];
  [params removeObjectForKey:@"dataDir"];
  NSDictionary *request = @{@"id" : @0, @"method" : call.method, @"params" : params};
  NSError *jsonError = nil;
  NSData *requestData = [NSJSONSerialization dataWithJSONObject:request options:0 error:&jsonError];
  if (requestData == nil) {
    result([FlutterError errorWithCode:@"BadArguments"
                              message:jsonError.localizedDescription ?: @"arguments are not JSON"
                              details:nil]);
    return;
  }
  if (_workers == nil) _workers = [[Cs3JvmWorkers alloc] initWithEngineDir:_engineDir];
  NSString *requestJson = [[NSString alloc] initWithData:requestData encoding:NSUTF8StringEncoding];
  [_workers submitAniyomiRequest:requestJson
                         dataDir:dataDir
                      completion:^(NSString *response) {
                        dispatch_async(dispatch_get_main_queue(), ^{
                          result(AniyomiResultFromResponse(response));
                        });
                      }];
}

@end
