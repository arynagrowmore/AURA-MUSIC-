package com.aura.music.aura_music

import android.media.audiofx.BassBoost
import android.media.audiofx.Equalizer
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : AudioServiceActivity() {
    private var equalizer: Equalizer? = null
    private var bassBoost: BassBoost? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.aura.music/eq")
            .setMethodCallHandler { call, result ->
                if (call.method == "setEq") {
                    try {
                        @Suppress("UNCHECKED_CAST")
                        val bands = call.argument<List<Double>>("bands") ?: listOf(0.0, 0.0, 0.0, 0.0, 0.0)
                        val boostOn = call.argument<Boolean>("bassBoost") ?: false

                        if (equalizer == null) {
                            equalizer = Equalizer(0, 0).apply { enabled = true }
                        }
                        equalizer?.let { eq ->
                            eq.enabled = true
                            val range = eq.bandLevelRange
                            val minLv = range[0].toInt()
                            val maxLv = range[1].toInt()
                            val numBands = eq.numberOfBands.toInt()
                            for (i in 0 until minOf(numBands, bands.size)) {
                                val db = bands[i].coerceIn(-12.0, 12.0)
                                val millibels = (db * 100.0).toInt().coerceIn(minLv, maxLv).toShort()
                                eq.setBandLevel(i.toShort(), millibels)
                            }
                        }

                        if (bassBoost == null) {
                            bassBoost = BassBoost(0, 0)
                        }
                        bassBoost?.let { bb ->
                            bb.enabled = boostOn
                            if (boostOn && bb.strengthSupported) {
                                bb.setStrength(750.toShort())
                            }
                        }
                        result.success(true)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                } else {
                    result.notImplemented()
                }
            }
    }

    override fun onDestroy() {
        try {
            equalizer?.release()
            bassBoost?.release()
        } catch (_: Exception) {}
        super.onDestroy()
    }
}
