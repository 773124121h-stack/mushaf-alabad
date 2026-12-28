#!/usr/bin/env python3
"""Injects native Android MethodChannel into MainActivity.kt for sensor-based auto-rotate."""
import glob
import os
import re

kt_files = glob.glob("android/app/src/main/kotlin/**/MainActivity.kt", recursive=True)
if not kt_files:
    raise SystemExit("ERROR: MainActivity.kt not found under android/app/src/main/kotlin")

kt_path = kt_files[0]
with open(kt_path, "r", encoding="utf-8") as f:
    orig = f.read()

pkg_match = re.search(r"^package\s+[^\r\n]+", orig, re.M)
pkg_line = pkg_match.group(0) if pkg_match else "package com.alabad.mushaf_alabad"

kt_code = f"""{pkg_line}

import android.content.pm.ActivityInfo
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {{
    private val CHANNEL = "com.alabad.mushaf/orientation"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {{
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler {{ call, result ->
                when (call.method) {{
                    "setSensorAutoRotate" -> {{
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        requestedOrientation = if (enabled) {{
                            ActivityInfo.SCREEN_ORIENTATION_SENSOR
                        }} else {{
                            ActivityInfo.SCREEN_ORIENTATION_UNSPECIFIED
                        }}
                        result.success(true)
                    }}
                    else -> result.notImplemented()
                }}
            }}
    }}
}}
"""

with open(kt_path, "w", encoding="utf-8") as f:
    f.write(kt_code)

print(f"Patched {kt_path} with sensor auto-rotate MethodChannel.")
