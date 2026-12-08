package mihon.core.common.extensions

import kotlinx.serialization.json.JsonObject

/** An empty JSON object, as Mihon's `JsonObject.EMPTY` companion accessor. */
val JsonObject.Companion.EMPTY: JsonObject
    get() = JsonObject(emptyMap())
