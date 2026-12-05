package ai.quranlab.tajweedformer.flutter

import ai.quranlab.tajweedformer.TajweedReferenceCrossAyah
import ai.quranlab.tajweedformer.TajweedReferenceWord
import java.io.File
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/**
 * Contract section 43 (SDK 4.1.0): the records the Android SDK gives (`reference.words`, `reference.crossAyah`) as the
 * canonical JSON of 43.5.4 that the plugin sends to Dart, byte for byte for every vector of the contract
 * (the plugin's test/fixtures/reference_vectors). The SDK's record types have no public constructor; the records here
 * are the SDK's own, made by its own reader of that JSON (found by reflection, test only), so what is checked is the
 * plugin's reading of their public properties.
 */
class ReferenceWireTest {
    private val dir = File("../test/fixtures/reference_vectors")

    /** The SDK's internal `ReferenceRecords.parse` (its JVM name carries the module's name), and the record it gives. */
    private fun sdkRecords(json: String): Pair<List<TajweedReferenceWord>, TajweedReferenceCrossAyah> {
        val holder = Class.forName("ai.quranlab.tajweedformer.ReferenceRecords")
        val instance = holder.getField("INSTANCE").get(null)
        val parse = holder.methods.first { it.name == "parse" || it.name.startsWith("parse$") }
        val ayah = parse.invoke(instance, json)!!
        fun get(name: String): Any? = ayah.javaClass.methods.first { it.name == name || it.name.startsWith("$name$") }.invoke(ayah)
        @Suppress("UNCHECKED_CAST")
        return (get("getWords") as List<TajweedReferenceWord>) to (get("getCrossAyah") as TajweedReferenceCrossAyah)
    }

    @Test
    fun everyVectorsRecordsAreTheirCanonicalBytes() {
        val files = dir.listFiles { f -> f.name.matches(Regex("""\d+_\d+\.json""")) }!!.sortedBy { it.name }
        assertEquals(41, files.size, "the contract's 41 vectors in ${dir.absolutePath}")
        for (f in files) {
            val text = f.readText().removeSuffix("\n")
            // {"surah":S,"ayah":A,"words":[...],"crossAyah":{...}}
            val w = text.indexOf(",\"words\":") + 9
            val c = text.lastIndexOf(",\"crossAyah\":{") // (a form has its own "crossAyah": a boolean)
            val wordsJson = text.substring(w, c)
            val crossJson = text.substring(c + 13, text.length - 1)
            val (words, cross) = sdkRecords(text)
            assertEquals(wordsJson, Sdk.referenceWords(words), "${f.name}: words")
            assertEquals(crossJson, Sdk.referenceCrossAyah(cross), "${f.name}: crossAyah")
        }
    }

    @Test
    fun theJsonWriterWritesEachKindAsTheCanonicalJsonDoes() {
        val v = linkedMapOf("a" to 1, "b" to true, "c" to null, "d" to intArrayOf(), "e" to intArrayOf(0, 7), "f" to listOf("x", 2L),
            "g" to emptyList<Any>(), "h" to "q\"\\\u0001")
        assertEquals("""{"a":1,"b":true,"c":null,"d":[],"e":[0,7],"f":["x",2],"g":[],"h":"q\"\\\u0001"}""", Wire.json(v))
        assertEquals("consonant_length", Wire.spelling("CONSONANT_LENGTH"))
        assertEquals("fixed2", Wire.spelling("FIXED2"))
        assertTrue(runCatching { Wire.json(1.5) }.isFailure, "a double is no value of the records")
    }
}
