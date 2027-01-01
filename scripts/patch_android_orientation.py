#!/usr/bin/env python3
"""
Injects native Android Kotlin code & Widget XML resources for Mushaf Al-Abad:
- Sensor-based auto-rotate (MethodChannel com.alabad.mushaf/orientation)
- Smart volume-key page turning (yields to system volume automatically when audio is playing)
- Magnetic Qibla compass (SensorManager)
- Optional on-demand GPS location (LocationManager)
- Local daily Wird reminder notifications (AlarmManager + WirdAlarmReceiver)
- Compact Transparent Adaptive Home Screen & Lock Screen Widget (MushafWidgetProvider + XML)
"""
import glob
import os
import re

kt_files = glob.glob("android/app/src/main/kotlin/**/MainActivity.kt", recursive=True)
if not kt_files:
    raise SystemExit("ERROR: MainActivity.kt not found under android/app/src/main/kotlin")

kt_path = kt_files[0]
kt_dir = os.path.dirname(kt_path)
with open(kt_path, "r", encoding="utf-8") as f:
    orig = f.read()

pkg_match = re.search(r"^package\s+([^\r\n]+)", orig, re.M)
pkg_name = pkg_match.group(1).strip() if pkg_match else "com.alabad.mushaf_alabad"
pkg_line = f"package {pkg_name}"

# 1. Write MainActivity.kt
main_activity_kt = f"""{pkg_line}

import android.Manifest
import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.IntentFilter
import android.content.Intent
import android.content.pm.ActivityInfo
import android.content.pm.PackageManager
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.GeomagneticField
import android.hardware.SensorManager
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.os.Handler
import android.os.Looper
import android.location.Location
import android.location.LocationManager
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.view.KeyEvent
import android.view.WindowManager
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import java.util.Calendar

class MainActivity : FlutterActivity(), SensorEventListener {{
    private val ORIENTATION_CHANNEL = "com.alabad.mushaf/orientation"
    private val NATIVE_CHANNEL = "com.alabad.mushaf/native"
    private var nativeChannel: MethodChannel? = null

    private var volumeKeysEnabled: Boolean = false
    private var audioPlaying: Boolean = false
    private var launchWirdPage: Int? = null
    private var launchShortcut: String? = null

    private var sensorManager: SensorManager? = null
    private var accelData: FloatArray? = null
    private var magnetData: FloatArray? = null
    private var compassListening: Boolean = false
    private var compassDesired: Boolean = false
    private var usingRotationVector: Boolean = false
    private var smoothSin: Double = 0.0
    private var smoothCos: Double = 0.0
    private var hasSmoothHeading: Boolean = false
    private var compassDeclination: Float = 0f
    private var lastHeadingSent: Long = 0L
    private var autoBrightnessEnabled: Boolean = false
    private var lightListening: Boolean = false
    private var bgWakeLock: PowerManager.WakeLock? = null
    private val bgAudioDismissHandler = Handler(Looper.getMainLooper())
    private var bgAudioDismissRunnable: Runnable? = null
    private var bgAudioReceiverRegistered: Boolean = false
    private val bgAudioDynamicReceiver = object : BroadcastReceiver() {{
        override fun onReceive(context: Context?, intent: Intent?) {{
            val act = intent?.action ?: return
            if (act == BgAudioControlReceiver.ACTION_TOGGLE) {{
                dispatchBgAudioActionFromReceiver("toggle")
            }} else if (act == BgAudioControlReceiver.ACTION_STOP) {{
                dispatchBgAudioActionFromReceiver("stop")
                cancelBgAudioDismissTimer()
                releaseBgWakeLock()
                val nm = getSystemService(Context.NOTIFICATION_SERVICE) as? android.app.NotificationManager
                nm?.cancel(7720)
            }}
        }}
    }}

    private var pendingLocationResult: MethodChannel.Result? = null
    private val REQ_LOCATION = 4011
    private val REQ_NOTIF = 4012

    override fun onCreate(savedInstanceState: Bundle?) {{
        super.onCreate(savedInstanceState)
        activeInstance = this
        extractWirdPage(intent)
        extractShortcut(intent)
        try {{
            val filter = IntentFilter().apply {{
                addAction(BgAudioControlReceiver.ACTION_TOGGLE)
                addAction(BgAudioControlReceiver.ACTION_STOP)
            }}
            if (Build.VERSION.SDK_INT >= 33) {{
                registerReceiver(bgAudioDynamicReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
            }} else {{
                @Suppress("DEPRECATION")
                registerReceiver(bgAudioDynamicReceiver, filter)
            }}
            bgAudioReceiverRegistered = true
        }} catch (_: Exception) {{}}
    }}

    override fun onDestroy() {{
        cancelBgAudioDismissTimer()
        releaseBgWakeLock()
        if (bgAudioReceiverRegistered) {{
            try {{
                unregisterReceiver(bgAudioDynamicReceiver)
            }} catch (_: Exception) {{}}
            bgAudioReceiverRegistered = false
        }}
        if (activeInstance == this) activeInstance = null
        super.onDestroy()
    }}

    override fun onNewIntent(intent: Intent) {{
        super.onNewIntent(intent)
        setIntent(intent)
        val p = extractWirdPage(intent)
        if (p != null) {{
            nativeChannel?.invokeMethod("onOpenWirdPage", p)
        }}
        val sc = extractShortcut(intent)
        if (sc != null) {{
            nativeChannel?.invokeMethod("onOpenShortcut", sc)
        }}
    }}

    private fun extractShortcut(intent: Intent?): String? {{
        val sc = intent?.getStringExtra("mushaf_shortcut")
        if (!sc.isNullOrEmpty()) {{
            launchShortcut = sc
            return sc
        }}
        return null
    }}

    private fun extractWirdPage(intent: Intent?): Int? {{
        val p = intent?.getIntExtra("wird_target_page", -1) ?: -1
        if (p in 1..604) {{
            launchWirdPage = p
            return p
        }}
        return null
    }}

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {{
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, ORIENTATION_CHANNEL)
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

        nativeChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, NATIVE_CHANNEL)
        nativeChannel?.setMethodCallHandler {{ call, result ->
            when (call.method) {{
                "setVolumeKeysEnabled" -> {{
                    volumeKeysEnabled = call.argument<Boolean>("enabled") ?: false
                    result.success(true)
                }}
                "setAudioPlaying" -> {{
                    audioPlaying = call.argument<Boolean>("playing") ?: false
                    result.success(true)
                }}
                "consumeLaunchWirdPage" -> {{
                    val p = launchWirdPage
                    launchWirdPage = null
                    result.success(p)
                }}
                "startCompass" -> {{
                    result.success(startCompassSensors())
                }}
                "stopCompass" -> {{
                    compassDesired = false
                    stopCompassSensors()
                    result.success(true)
                }}
                "setCompassLocation" -> {{
                    val lat = (call.argument<Double>("lat") ?: 0.0).toFloat()
                    val lng = (call.argument<Double>("lng") ?: 0.0).toFloat()
                    try {{
                        compassDeclination = GeomagneticField(lat, lng, 0f, System.currentTimeMillis()).declination
                    }} catch (_: Exception) {{
                        compassDeclination = 0f
                    }}
                    result.success(true)
                }}
                "consumeLaunchShortcut" -> {{
                    val sc = launchShortcut
                    launchShortcut = null
                    result.success(sc)
                }}
                "scheduleAdhanAlarms" -> {{
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    val prayers = call.argument<List<Map<String, Any>>>("prayers") ?: emptyList()
                    val durationSec = call.argument<Int>("durationSec") ?: 15
                    val audioPath = call.argument<String>("audioPath") ?: ""
                    val volume = (call.argument<Double>("volume") ?: 0.85).toFloat().coerceIn(0f, 1f)
                    val vibrate = call.argument<Boolean>("vibrate") ?: true
                    val fadeIn = call.argument<Boolean>("fadeIn") ?: false
                    if (enabled && Build.VERSION.SDK_INT >= 33) {{
                        if (ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS)
                            != PackageManager.PERMISSION_GRANTED) {{
                            ActivityCompat.requestPermissions(this, arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQ_NOTIF)
                        }}
                    }}
                    AdhanAlarmReceiver.scheduleAll(this, enabled, prayers, durationSec, audioPath, volume, vibrate, fadeIn)
                    result.success(true)
                }}
                "stopAdhanNow" -> {{
                    AdhanAlarmReceiver.stopActivePlayback(this)
                    result.success(true)
                }}
                "scheduleDailyReminders" -> {{
                    val reminders = call.argument<List<Map<String, Any>>>("reminders") ?: emptyList()
                    if (reminders.isNotEmpty() && Build.VERSION.SDK_INT >= 33) {{
                        if (ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS)
                            != PackageManager.PERMISSION_GRANTED) {{
                            ActivityCompat.requestPermissions(this, arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQ_NOTIF)
                        }}
                    }}
                    DailyRemindersReceiver.scheduleAll(this, reminders)
                    result.success(true)
                }}
                "setBackgroundAudioNotification" -> {{
                    val show = call.argument<Boolean>("show") ?: false
                    val title = call.argument<String>("title") ?: "مصحف العابد"
                    val subtitle = call.argument<String>("subtitle") ?: "التلاوة الصوتية قيد التشغيل"
                    val isPlaying = call.argument<Boolean>("isPlaying") ?: true
                    if (show && Build.VERSION.SDK_INT >= 33) {{
                        if (ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS)
                            != PackageManager.PERMISSION_GRANTED) {{
                            ActivityCompat.requestPermissions(this, arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQ_NOTIF)
                        }}
                    }}
                    updateBackgroundAudioNotif(show, title, subtitle, isPlaying)
                    result.success(true)
                }}
                "setAutoBrightnessEnabled" -> {{
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    autoBrightnessEnabled = enabled
                    if (enabled) {{
                        startLightSensor()
                    }} else {{
                        stopLightSensor(resetWindow = true)
                    }}
                    result.success(true)
                }}
                "getCurrentLocation" -> {{
                    handleGetLocation(result)
                }}
                "scheduleWirdReminder" -> {{
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    val hour = call.argument<Int>("hour") ?: 20
                    val minute = call.argument<Int>("minute") ?: 0
                    val weekdays = call.argument<List<Int>>("weekdays") ?: listOf(1, 2, 3, 4, 5, 6, 7)
                    val targetPage = call.argument<Int>("targetPage") ?: 1
                    val title = call.argument<String>("title") ?: "حان موعد وردك القرآني"
                    val body = call.argument<String>("body") ?: "اضغط لفتح مصحف العابد"
                    if (enabled && Build.VERSION.SDK_INT >= 33) {{
                        if (ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS)
                            != PackageManager.PERMISSION_GRANTED
                        ) {{
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                REQ_NOTIF
                            )
                        }}
                    }}
                    scheduleWirdAlarm(this, enabled, hour, minute, weekdays, targetPage, title, body)
                    result.success(true)
                }}
                "updateWidgetData" -> {{
                    val prefs = getSharedPreferences("mushaf_widget_prefs", Context.MODE_PRIVATE)
                    val editor = prefs.edit()
                    editor.putBoolean("show_ayah", call.argument<Boolean>("showAyah") ?: true)
                    editor.putBoolean("show_date", call.argument<Boolean>("showDate") ?: true)
                    editor.putBoolean("show_clock", call.argument<Boolean>("showClock") ?: true)
                    editor.putBoolean("show_ramadan_countdown", call.argument<Boolean>("showRamadanCountdown") ?: false)
                    editor.putInt("hijri_month", call.argument<Int>("hijriMonth") ?: 0)
                    editor.putBoolean("show_prayers", call.argument<Boolean>("showPrayers") ?: true)
                    editor.putInt("interval_hours", call.argument<Int>("intervalHours") ?: 1)
                    editor.putString("widget_theme", call.argument<String>("widgetTheme") ?: "auto")
                    editor.putString("hijri_date", call.argument<String>("hijriDate") ?: "")
                    editor.putString("gregorian_date", call.argument<String>("gregorianDate") ?: "")
                    editor.putString("next_prayer_name", call.argument<String>("nextPrayerName") ?: "")
                    editor.putString("next_prayer_time", call.argument<String>("nextPrayerTime") ?: "")
                    editor.putString("prayers_summary", call.argument<String>("prayersSummary") ?: "")
                    editor.putString("city_name", call.argument<String>("cityName") ?: "")
                    val schedJson = call.argument<String>("prayerSchedule")
                    if (!schedJson.isNullOrEmpty()) {{
                        editor.putString("prayer_schedule_json", schedJson)
                    }}
                    val texts = call.argument<List<String>>("ayahTexts")
                    val refs = call.argument<List<String>>("ayahRefs")
                    if (texts != null && refs != null && texts.isNotEmpty()) {{
                        editor.putString("ayah_texts_json", JSONArray(texts).toString())
                        editor.putString("ayah_refs_json", JSONArray(refs).toString())
                    }}
                    val forceNext = call.argument<Boolean>("forceNextAyah") ?: false
                    if (forceNext) {{
                        val curIdx = prefs.getInt("ayah_index", 0)
                        editor.putInt("ayah_index", curIdx + 1)
                        editor.putLong("last_ayah_switch_ms", System.currentTimeMillis())
                    }}
                    editor.apply()
                    MushafWidgetProvider.refreshAllWidgets(this)
                    result.success(true)
                }}
                "scheduleCustomAlarms" -> {{
                    val raw = call.argument<String>("alarmsJson") ?: "[]"
                    DailyRemindersReceiver.scheduleCustomAlarms(this, raw)
                    result.success(true)
                }}
                else -> result.notImplemented()
            }}
        }}
    }}

    override fun onKeyDown(keyCode: Int, event: KeyEvent?): Boolean {{
        // أثناء تشغيل صوت القارئ تعود أزرار الصوت تلقائياً لرفع وخفض الصوت
        if (volumeKeysEnabled && !audioPlaying) {{
            if (keyCode == KeyEvent.KEYCODE_VOLUME_DOWN) {{
                nativeChannel?.invokeMethod("onVolumeKey", "down")
                return true
            }}
            if (keyCode == KeyEvent.KEYCODE_VOLUME_UP) {{
                nativeChannel?.invokeMethod("onVolumeKey", "up")
                return true
            }}
        }}
        return super.onKeyDown(keyCode, event)
    }}

    private fun startCompassSensors(): Boolean {{
        val sm = getSystemService(Context.SENSOR_SERVICE) as? SensorManager ?: return false
        sensorManager = sm
        stopCompassSensors()
        compassDesired = true
        accelData = null
        magnetData = null
        hasSmoothHeading = false

        val rotVec = sm.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR)
        if (rotVec != null) {{
            usingRotationVector = true
            sm.registerListener(this, rotVec, SensorManager.SENSOR_DELAY_UI)
            compassListening = true
            return true
        }}
        usingRotationVector = false
        val accel = sm.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)
        val magnet = sm.getDefaultSensor(Sensor.TYPE_MAGNETIC_FIELD)
        if (accel == null || magnet == null) return false
        sm.registerListener(this, accel, SensorManager.SENSOR_DELAY_UI)
        sm.registerListener(this, magnet, SensorManager.SENSOR_DELAY_UI)
        compassListening = true
        return true
    }}

    private fun stopCompassSensors() {{
        if (compassListening) {{
            sensorManager?.unregisterListener(this)
            compassListening = false
        }}
        accelData = null
        magnetData = null
        hasSmoothHeading = false
    }}

    private fun startLightSensor() {{
        val sm = sensorManager ?: (getSystemService(Context.SENSOR_SERVICE) as? SensorManager) ?: return
        sensorManager = sm
        val light = sm.getDefaultSensor(Sensor.TYPE_LIGHT) ?: return
        if (!lightListening) {{
            sm.registerListener(this, light, SensorManager.SENSOR_DELAY_NORMAL)
            lightListening = true
        }}
    }}

    private fun stopLightSensor(resetWindow: Boolean) {{
        if (lightListening) {{
            val sm = sensorManager ?: (getSystemService(Context.SENSOR_SERVICE) as? SensorManager)
            val light = sm?.getDefaultSensor(Sensor.TYPE_LIGHT)
            if (light != null) sm.unregisterListener(this, light)
            lightListening = false
        }}
        if (resetWindow) {{
            runOnUiThread {{
                val lp = window.attributes
                lp.screenBrightness = WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
                window.attributes = lp
            }}
        }}
    }}

    override fun onPause() {{
        super.onPause()
        stopCompassSensors()
        stopLightSensor(resetWindow = false)
    }}

    override fun onResume() {{
        super.onResume()
        if (compassDesired && !compassListening) {{
            startCompassSensors()
        }}
        if (autoBrightnessEnabled && !lightListening) {{
            startLightSensor()
        }}
    }}

    override fun onSensorChanged(event: SensorEvent) {{
        if (event.sensor.type == Sensor.TYPE_LIGHT) {{
            if (autoBrightnessEnabled && event.values.isNotEmpty()) {{
                val lux = event.values[0].coerceAtLeast(0f)
                val target = when {{
                    lux < 5f -> 0.12f
                    lux < 25f -> 0.25f
                    lux < 100f -> 0.45f
                    lux < 400f -> 0.70f
                    else -> 0.95f
                }}
                runOnUiThread {{
                    val lp = window.attributes
                    val cur = if (lp.screenBrightness < 0f) target else lp.screenBrightness
                    lp.screenBrightness = (cur * 0.75f + target * 0.25f).coerceIn(0.08f, 1.0f)
                    window.attributes = lp
                }}
            }}
            return
        }}
        var rawAzDeg: Double? = null
        if (usingRotationVector && event.sensor.type == Sensor.TYPE_ROTATION_VECTOR) {{
            val rMat = FloatArray(9)
            val orient = FloatArray(3)
            SensorManager.getRotationMatrixFromVector(rMat, event.values)
            SensorManager.getOrientation(rMat, orient)
            rawAzDeg = Math.toDegrees(orient[0].toDouble())
        }} else if (!usingRotationVector) {{
            if (event.sensor.type == Sensor.TYPE_ACCELEROMETER) {{
                accelData = event.values.clone()
            }} else if (event.sensor.type == Sensor.TYPE_MAGNETIC_FIELD) {{
                magnetData = event.values.clone()
            }}
            val a = accelData ?: return
            val m = magnetData ?: return
            val rMat = FloatArray(9)
            val iMat = FloatArray(9)
            if (SensorManager.getRotationMatrix(rMat, iMat, a, m)) {{
                val orient = FloatArray(3)
                SensorManager.getOrientation(rMat, orient)
                rawAzDeg = Math.toDegrees(orient[0].toDouble())
            }}
        }}
        val deg = rawAzDeg ?: return
        val trueDeg = (deg + compassDeclination.toDouble() + 360.0) % 360.0
        val rad = Math.toRadians(trueDeg)
        val alpha = 0.25
        if (!hasSmoothHeading) {{
            smoothSin = Math.sin(rad)
            smoothCos = Math.cos(rad)
            hasSmoothHeading = true
        }} else {{
            smoothSin = alpha * Math.sin(rad) + (1.0 - alpha) * smoothSin
            smoothCos = alpha * Math.cos(rad) + (1.0 - alpha) * smoothCos
        }}
        val now = System.currentTimeMillis()
        if (now - lastHeadingSent < 65) return
        val smoothAz = ((Math.toDegrees(Math.atan2(smoothSin, smoothCos)) + 360.0) % 360.0)
        lastHeadingSent = now
        nativeChannel?.invokeMethod("onCompassHeading", smoothAz)
    }}

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {{
        if (sensor == null) return
        if (sensor.type == Sensor.TYPE_MAGNETIC_FIELD || sensor.type == Sensor.TYPE_ROTATION_VECTOR) {{
            val level = when (accuracy) {{
                SensorManager.SENSOR_STATUS_ACCURACY_HIGH -> "high"
                SensorManager.SENSOR_STATUS_ACCURACY_MEDIUM -> "medium"
                else -> "low"
            }}
            nativeChannel?.invokeMethod("onCompassAccuracy", level)
        }}
    }}

    private fun acquireBgWakeLock() {{
        try {{
            if (bgWakeLock == null) {{
                val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager ?: return
                bgWakeLock = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "mushaf_alabad:bg_audio")
                bgWakeLock?.setReferenceCounted(false)
            }}
            if (bgWakeLock?.isHeld != true) {{
                bgWakeLock?.acquire(4 * 60 * 60 * 1000L)
            }}
        }} catch (_: Exception) {{}}
    }}

    private fun releaseBgWakeLock() {{
        try {{
            if (bgWakeLock?.isHeld == true) {{
                bgWakeLock?.release()
            }}
        }} catch (_: Exception) {{}}
    }}

    private fun cancelBgAudioDismissTimer() {{
        bgAudioDismissRunnable?.let {{ bgAudioDismissHandler.removeCallbacks(it) }}
        bgAudioDismissRunnable = null
    }}

    private fun updateBackgroundAudioNotif(show: Boolean, title: String, subtitle: String, isPlaying: Boolean) {{
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as? android.app.NotificationManager ?: return
        val chId = "mushaf_bg_audio"
        cancelBgAudioDismissTimer()
        if (!show) {{
            releaseBgWakeLock()
            nm.cancel(7720)
            return
        }}
        if (isPlaying) {{
            acquireBgWakeLock()
        }} else {{
            releaseBgWakeLock()
            val r = Runnable {{
                releaseBgWakeLock()
                nm.cancel(7720)
            }}
            bgAudioDismissRunnable = r
            bgAudioDismissHandler.postDelayed(r, 3 * 60 * 1000L)
        }}
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {{
            val ch = android.app.NotificationChannel(chId, "تلاوة مصحف العابد", android.app.NotificationManager.IMPORTANCE_LOW)
            ch.lockscreenVisibility = android.app.Notification.VISIBILITY_PUBLIC
            nm.createNotificationChannel(ch)
        }}
        val openIntent = Intent(this, MainActivity::class.java).apply {{
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }}
        val pi = PendingIntent.getActivity(
            this, 7721, openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val toggleIntent = Intent(BgAudioControlReceiver.ACTION_TOGGLE).apply {{
            setPackage(packageName)
        }}
        val togglePi = PendingIntent.getBroadcast(
            this, 7722, toggleIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val stopIntent = Intent(BgAudioControlReceiver.ACTION_STOP).apply {{
            setPackage(packageName)
        }}
        val stopPi = PendingIntent.getBroadcast(
            this, 7723, stopIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {{
            android.app.Notification.Builder(this, chId)
        }} else {{
            @Suppress("DEPRECATION")
            android.app.Notification.Builder(this)
        }}
        @Suppress("DEPRECATION")
        val notif = builder
            .setSmallIcon(applicationInfo.icon)
            .setContentTitle(title)
            .setContentText(subtitle)
            .setOngoing(isPlaying)
            .setVisibility(android.app.Notification.VISIBILITY_PUBLIC)
            .setContentIntent(pi)
            .addAction(0, if (isPlaying) "إيقاف مؤقت" else "استئناف", togglePi)
            .addAction(0, "إيقاف", stopPi)
            .build()
        nm.notify(7720, notif)
    }}

    fun dispatchBgAudioActionFromReceiver(action: String) {{
        runOnUiThread {{
            nativeChannel?.invokeMethod("onBgAudioAction", action)
        }}
    }}

    private fun handleGetLocation(result: MethodChannel.Result) {{
        val fineOk = ContextCompat.checkSelfPermission(this, Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED
        val coarseOk = ContextCompat.checkSelfPermission(this, Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED
        if (!fineOk && !coarseOk) {{
            pendingLocationResult = result
            ActivityCompat.requestPermissions(
                this,
                arrayOf(Manifest.permission.ACCESS_COARSE_LOCATION, Manifest.permission.ACCESS_FINE_LOCATION),
                REQ_LOCATION
            )
            return
        }}
        returnLastKnownLocation(result)
    }}

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {{
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_LOCATION) {{
            val res = pendingLocationResult
            pendingLocationResult = null
            if (res != null) {{
                val granted = grantResults.any {{ it == PackageManager.PERMISSION_GRANTED }}
                if (granted) {{
                    returnLastKnownLocation(res)
                }} else {{
                    res.success(null)
                }}
            }}
        }}
    }}

    @Suppress("MissingPermission")
    private fun returnLastKnownLocation(result: MethodChannel.Result) {{
        try {{
            val lm = getSystemService(Context.LOCATION_SERVICE) as? LocationManager
            if (lm == null) {{
                result.success(null)
                return
            }}
            val providers = listOf(LocationManager.GPS_PROVIDER, LocationManager.NETWORK_PROVIDER, LocationManager.PASSIVE_PROVIDER)
            var best: Location? = null
            for (p in providers) {{
                try {{
                    val loc = lm.getLastKnownLocation(p)
                    if (loc != null && (best == null || loc.time > best.time)) {{
                        best = loc
                    }}
                }} catch (_: Exception) {{}}
            }}
            if (best != null) {{
                result.success(mapOf("lat" to best.latitude, "lng" to best.longitude))
            }} else {{
                result.success(null)
            }}
        }} catch (_: Exception) {{
            result.success(null)
        }}
    }}

    companion object {{
        var activeInstance: MainActivity? = null

        fun scheduleWirdAlarm(
            context: Context,
            enabled: Boolean,
            hour: Int,
            minute: Int,
            weekdays: List<Int>,
            targetPage: Int,
            title: String,
            body: String
        ) {{
            val prefs = context.getSharedPreferences("mushaf_wird_prefs", Context.MODE_PRIVATE)
            prefs.edit()
                .putBoolean("enabled", enabled)
                .putInt("hour", hour)
                .putInt("minute", minute)
                .putString("weekdays", weekdays.joinToString(","))
                .putInt("target_page", targetPage)
                .putString("title", title)
                .putString("body", body)
                .apply()

            val am = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
            val intent = Intent(context, WirdAlarmReceiver::class.java)
            val pi = PendingIntent.getBroadcast(
                context,
                7011,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            am.cancel(pi)
            if (!enabled) return

            val cal = Calendar.getInstance().apply {{
                set(Calendar.HOUR_OF_DAY, hour)
                set(Calendar.MINUTE, minute)
                set(Calendar.SECOND, 0)
                set(Calendar.MILLISECOND, 0)
                if (timeInMillis <= System.currentTimeMillis()) {{
                    add(Calendar.DAY_OF_YEAR, 1)
                }}
            }}
            am.setInexactRepeating(
                AlarmManager.RTC_WAKEUP,
                cal.timeInMillis,
                AlarmManager.INTERVAL_DAY,
                pi
            )
        }}
    }}
}}
"""

# 2. Write WirdAlarmReceiver.kt
wird_receiver_kt = f"""{pkg_line}

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat
import java.util.Calendar

class WirdAlarmReceiver : BroadcastReceiver() {{
    override fun onReceive(context: Context, intent: Intent?) {{
        val prefs = context.getSharedPreferences("mushaf_wird_prefs", Context.MODE_PRIVATE)
        val enabled = prefs.getBoolean("enabled", false)
        if (!enabled) return

        val hour = prefs.getInt("hour", 20)
        val minute = prefs.getInt("minute", 0)
        val daysRaw = prefs.getString("weekdays", "1,2,3,4,5,6,7") ?: "1,2,3,4,5,6,7"
        val weekdays = daysRaw.split(",").mapNotNull {{ it.trim().toIntOrNull() }}
        val targetPage = prefs.getInt("target_page", 1)
        val title = prefs.getString("title", "حان موعد وردك القرآني اليومي") ?: "حان موعد وردك القرآني اليومي"
        val body = prefs.getString("body", "اضغط لفتح مصحف العابد عند صفحة $targetPage") ?: "اضغط لفتح مصحف العابد"

        if (intent?.action == Intent.ACTION_BOOT_COMPLETED) {{
            MainActivity.scheduleWirdAlarm(context, true, hour, minute, weekdays, targetPage, title, body)
            return
        }}

        val calDow = Calendar.getInstance().get(Calendar.DAY_OF_WEEK)
        val isoDow = if (calDow == Calendar.SUNDAY) 7 else (calDow - 1)
        if (weekdays.isNotEmpty() && !weekdays.contains(isoDow)) return

        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
        val channelId = "mushaf_wird_channel"
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {{
            val ch = NotificationChannel(
                channelId,
                "تذكير الورد اليومي",
                NotificationManager.IMPORTANCE_DEFAULT
            )
            nm.createNotificationChannel(ch)
        }}

        val openIntent = Intent(context, MainActivity::class.java).apply {{
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra("wird_target_page", targetPage)
        }}
        val pi = PendingIntent.getActivity(
            context,
            7012,
            openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val notif = NotificationCompat.Builder(context, channelId)
            .setSmallIcon(context.applicationInfo.icon)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setAutoCancel(true)
            .setContentIntent(pi)
            .build()

        nm.notify(7015, notif)
    }}
}}
"""

# 3. Write MushafWidgetProvider.kt (Transparent Adaptive + Compact + Lock Screen support)
widget_provider_kt = f"""{pkg_line}

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Color
import android.view.View
import android.widget.RemoteViews
import org.json.JSONArray

class MushafWidgetProvider : AppWidgetProvider() {{

    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {{
        for (id in appWidgetIds) {{
            updateSingleWidget(context, appWidgetManager, id, forceNext = false)
        }}
    }}

    override fun onReceive(context: Context, intent: Intent) {{
        super.onReceive(context, intent)
        if (intent.action == ACTION_NEXT_AYAH) {{
            val mgr = AppWidgetManager.getInstance(context)
            val ids = mgr.getAppWidgetIds(ComponentName(context, MushafWidgetProvider::class.java))
            for (id in ids) {{
                updateSingleWidget(context, mgr, id, forceNext = true)
            }}
        }}
    }}

    companion object {{
        const val ACTION_NEXT_AYAH = "com.alabad.mushaf.ACTION_WIDGET_NEXT_AYAH"

        fun refreshAllWidgets(context: Context) {{
            val mgr = AppWidgetManager.getInstance(context)
            val ids = mgr.getAppWidgetIds(ComponentName(context, MushafWidgetProvider::class.java))
            for (id in ids) {{
                updateSingleWidget(context, mgr, id, forceNext = false)
            }}
        }}

        private fun updateSingleWidget(
            context: Context,
            appWidgetManager: AppWidgetManager,
            appWidgetId: Int,
            forceNext: Boolean
        ) {{
            val prefs = context.getSharedPreferences("mushaf_widget_prefs", Context.MODE_PRIVATE)
            val showAyah = prefs.getBoolean("show_ayah", true)
            val showDate = prefs.getBoolean("show_date", true)
            val showClock = prefs.getBoolean("show_clock", true)
            val showRamadanCountdown = prefs.getBoolean("show_ramadan_countdown", false)
            val hijriMonth = prefs.getInt("hijri_month", 0)
            val showPrayers = prefs.getBoolean("show_prayers", true)
            val intervalHours = prefs.getInt("interval_hours", 1).coerceAtLeast(1)
            val theme = prefs.getString("widget_theme", "auto") ?: "auto"

            val hijri = prefs.getString("hijri_date", "مصحف العابد") ?: "مصحف العابد"
            val greg = prefs.getString("gregorian_date", "") ?: ""
            val nextName = prefs.getString("next_prayer_name", "") ?: ""
            val nextTime = prefs.getString("next_prayer_time", "") ?: ""

            val textsJson = prefs.getString("ayah_texts_json", null)
            val refsJson = prefs.getString("ayah_refs_json", null)
            var ayahText = "﴿أَلَا بِذِكْرِ اللَّهِ تَطْمَئِنُّ الْقُلُوبُ﴾"
            var ayahRef = "الرعد: 28"

            if (textsJson != null && refsJson != null) {{
                try {{
                    val tArr = JSONArray(textsJson)
                    val rArr = JSONArray(refsJson)
                    if (tArr.length() > 0) {{
                        val nowMs = System.currentTimeMillis()
                        val lastSwitch = prefs.getLong("last_ayah_switch_ms", 0L)
                        var idx = prefs.getInt("ayah_index", 0)
                        val intervalMs = intervalHours.toLong() * 3600L * 1000L
                        if (forceNext || (nowMs - lastSwitch) >= intervalMs) {{
                            idx = (idx + 1) % tArr.length()
                            prefs.edit()
                                .putInt("ayah_index", idx)
                                .putLong("last_ayah_switch_ms", nowMs)
                                .apply()
                        }}
                        val safeIdx = ((idx % tArr.length()) + tArr.length()) % tArr.length()
                        ayahText = tArr.optString(safeIdx, ayahText)
                        ayahRef = rArr.optString(safeIdx, ayahRef)
                    }}
                }} catch (_: Exception) {{}}
            }}

            val isSysNight = (context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES
            val useEmerald = theme == "emerald"
            val useDarkText = theme == "transparent_dark" || (theme == "auto" && !isSysNight)

            val views = RemoteViews(context.packageName, R.layout.mushaf_widget_layout)
            views.setInt(
                R.id.widget_root,
                "setBackgroundResource",
                if (useEmerald) R.drawable.widget_bg else R.drawable.widget_bg_transparent
            )

            val primaryColor = if (useEmerald) Color.WHITE else if (useDarkText) Color.parseColor("#111714") else Color.WHITE
            val secondaryColor = if (useEmerald) Color.parseColor("#CCFFFFFF") else if (useDarkText) Color.parseColor("#B8111714") else Color.parseColor("#D8FFFFFF")
            val accentColor = if (useEmerald) Color.parseColor("#E5C158") else if (useDarkText) Color.parseColor("#0B3B2E") else Color.parseColor("#E5C158")

            views.setTextColor(R.id.widget_clock, primaryColor)
            views.setViewVisibility(R.id.widget_clock, if (showClock) View.VISIBLE else View.GONE)
            views.setTextColor(R.id.widget_hijri, accentColor)
            views.setTextColor(R.id.widget_greg, secondaryColor)
            views.setTextColor(R.id.widget_btn_refresh, accentColor)
            views.setTextColor(R.id.widget_ayah_text, primaryColor)
            views.setTextColor(R.id.widget_ayah_ref, accentColor)
            views.setTextColor(R.id.widget_prayer_text, accentColor)

            views.setViewVisibility(R.id.widget_date_row, if (showDate) View.VISIBLE else View.GONE)
            views.setTextViewText(R.id.widget_hijri, hijri)
            views.setTextViewText(R.id.widget_greg, greg)

            views.setViewVisibility(R.id.widget_ayah_box, if (showAyah) View.VISIBLE else View.GONE)
            views.setTextViewText(R.id.widget_ayah_text, ayahText)
            views.setTextViewText(R.id.widget_ayah_ref, "— $ayahRef")

            var dynName = nextName
            var dynTime = nextTime
            try {{
                val schedRaw = prefs.getString("prayer_schedule_json", "") ?: ""
                if (schedRaw.isNotEmpty()) {{
                    val arr = JSONArray(schedRaw)
                    val nowCal = java.util.Calendar.getInstance()
                    val nowMin = nowCal.get(java.util.Calendar.HOUR_OF_DAY) * 60 + nowCal.get(java.util.Calendar.MINUTE)
                    var found = false
                    for (i in 0 until arr.length()) {{
                        val o = arr.getJSONObject(i)
                        val pMin = o.optInt("hour", 0) * 60 + o.optInt("minute", 0)
                        if (pMin > nowMin) {{
                            dynName = o.optString("name", dynName)
                            dynTime = o.optString("label", dynTime)
                            found = true
                            break
                        }}
                    }}
                    if (!found && arr.length() > 0) {{
                        val first = arr.getJSONObject(0)
                        dynName = first.optString("name", "الفجر")
                        dynTime = first.optString("label", dynTime)
                    }}
                }}
            }} catch (_: Exception) {{}}
            val hasPrayer = showPrayers && dynName.isNotEmpty()
            views.setViewVisibility(R.id.widget_prayer_bar, if (hasPrayer) View.VISIBLE else View.GONE)
            if (hasPrayer) {{
                views.setTextViewText(R.id.widget_prayer_text, "الصلاة القادمة: $dynName ($dynTime)")
            }}

            // عدّاد الإفطار والسحور الاختياري (يظهر تلقائياً في شهر رمضان فقط ويختفي في 1 شوال)
            val isRamadan = (hijriMonth == 9) || hijri.contains("رمضان")
            var ramadanShown = false
            if (showRamadanCountdown && isRamadan) {{
                try {{
                    val schedRaw = prefs.getString("prayer_schedule_json", "") ?: ""
                    if (schedRaw.isNotEmpty()) {{
                        val arr = JSONArray(schedRaw)
                        var fajrMin = -1
                        var maghribMin = -1
                        for (i in 0 until arr.length()) {{
                            val o = arr.getJSONObject(i)
                            val n = o.optString("name", "")
                            val pMin = o.optInt("hour", 0) * 60 + o.optInt("minute", 0)
                            if (n.contains("الفجر")) fajrMin = pMin
                            if (n.contains("المغرب")) maghribMin = pMin
                        }}
                        if (fajrMin >= 0 && maghribMin > fajrMin) {{
                            val nowCal = java.util.Calendar.getInstance()
                            val nowSec = nowCal.get(java.util.Calendar.HOUR_OF_DAY) * 3600 +
                                nowCal.get(java.util.Calendar.MINUTE) * 60 +
                                nowCal.get(java.util.Calendar.SECOND)
                            val fajrSec = fajrMin * 60
                            val imsakSec = (fajrMin - 10).coerceAtLeast(0) * 60
                            val maghribSec = maghribMin * 60
                            val label: String
                            val diffSec: Long
                            if (nowSec in fajrSec until maghribSec) {{
                                label = "🌙 متبقي على الإفطار:"
                                diffSec = (maghribSec - nowSec).toLong()
                            }} else if (nowSec in imsakSec until fajrSec) {{
                                label = "🌙 متبقي على الفجر:"
                                diffSec = (fajrSec - nowSec).toLong()
                            }} else {{
                                label = "🌙 متبقي على الإمساك:"
                                diffSec = if (nowSec < imsakSec) {{
                                    (imsakSec - nowSec).toLong()
                                }} else {{
                                    ((24 * 3600 - nowSec) + imsakSec).toLong()
                                }}
                            }}
                            views.setViewVisibility(R.id.widget_ramadan_bar, View.VISIBLE)
                            views.setTextColor(R.id.widget_ramadan_label, accentColor)
                            views.setTextColor(R.id.widget_ramadan_chrono, primaryColor)
                            if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.N) {{
                                views.setTextViewText(R.id.widget_ramadan_label, label)
                                views.setViewVisibility(R.id.widget_ramadan_chrono, View.VISIBLE)
                                views.setChronometerCountDown(R.id.widget_ramadan_chrono, true)
                                val baseElapsed = android.os.SystemClock.elapsedRealtime() + diffSec * 1000L
                                views.setChronometer(R.id.widget_ramadan_chrono, baseElapsed, null, true)
                            }} else {{
                                val hh = diffSec / 3600
                                val mm = (diffSec % 3600) / 60
                                views.setTextViewText(R.id.widget_ramadan_label, "$label ${{hh}}س ${{mm}}د")
                                views.setViewVisibility(R.id.widget_ramadan_chrono, View.GONE)
                            }}
                            ramadanShown = true
                        }}
                    }}
                }} catch (_: Exception) {{}}
            }}
            if (!ramadanShown) {{
                views.setViewVisibility(R.id.widget_ramadan_bar, View.GONE)
            }}

            val openIntent = Intent(context, MainActivity::class.java).apply {{
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }}
            val openPi = PendingIntent.getActivity(
                context,
                8011,
                openIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.widget_root, openPi)

            val nextIntent = Intent(context, MushafWidgetProvider::class.java).apply {{
                action = ACTION_NEXT_AYAH
            }}
            val nextPi = PendingIntent.getBroadcast(
                context,
                8012,
                nextIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.widget_btn_refresh, nextPi)

            appWidgetManager.updateAppWidget(appWidgetId, views)
        }}
    }}
}}
"""

with open(kt_path, "w", encoding="utf-8") as f:
    f.write(main_activity_kt)
with open(os.path.join(kt_dir, "WirdAlarmReceiver.kt"), "w", encoding="utf-8") as f:
    f.write(wird_receiver_kt)
with open(os.path.join(kt_dir, "MushafWidgetProvider.kt"), "w", encoding="utf-8") as f:
    f.write(widget_provider_kt)

# 4. Write Widget XML resources (Compact + Transparent + Lock Screen category)
res_dir = "android/app/src/main/res"
os.makedirs(os.path.join(res_dir, "drawable"), exist_ok=True)
os.makedirs(os.path.join(res_dir, "layout"), exist_ok=True)
os.makedirs(os.path.join(res_dir, "xml"), exist_ok=True)

widget_bg_xml = """<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android"
    android:shape="rectangle">
    <gradient
        android:angle="135"
        android:startColor="#E60B3B2E"
        android:endColor="#E606241B" />
    <corners android:radius="18dp" />
    <stroke
        android:width="1.2dp"
        android:color="#D4AF37" />
</shape>
"""

widget_bg_transparent_xml = """<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android"
    android:shape="rectangle">
    <solid android:color="#00000000" />
</shape>
"""

widget_layout_xml = """<?xml version="1.0" encoding="utf-8"?>
<LinearLayout xmlns:android="http://schemas.android.com/apk/res/android"
    android:id="@+id/widget_root"
    android:layout_width="match_parent"
    android:layout_height="match_parent"
    android:background="@drawable/widget_bg_transparent"
    android:layoutDirection="rtl"
    android:orientation="vertical"
    android:paddingLeft="10dp"
    android:paddingTop="6dp"
    android:paddingRight="10dp"
    android:paddingBottom="6dp">

    <TextClock
        android:id="@+id/widget_clock"
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:gravity="center"
        android:format12Hour="hh:mm a"
        android:format24Hour="HH:mm"
        android:shadowColor="#66000000"
        android:shadowDx="0"
        android:shadowDy="1"
        android:shadowRadius="2"
        android:textColor="#FFFFFF"
        android:textSize="20sp"
        android:textStyle="bold"
        android:paddingBottom="2dp" />

    <LinearLayout
        android:id="@+id/widget_date_row"
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:gravity="center_vertical"
        android:orientation="horizontal">

        <TextView
            android:id="@+id/widget_hijri"
            android:layout_width="wrap_content"
            android:layout_height="wrap_content"
            android:maxLines="1"
            android:shadowColor="#66000000"
            android:shadowDx="0"
            android:shadowDy="1"
            android:shadowRadius="2"
            android:text="مصحف العابد"
            android:textColor="#E5C158"
            android:textSize="12sp"
            android:textStyle="bold" />

        <TextView
            android:id="@+id/widget_greg"
            android:layout_width="0dp"
            android:layout_height="wrap_content"
            android:layout_weight="1"
            android:ellipsize="end"
            android:maxLines="1"
            android:paddingStart="8dp"
            android:paddingEnd="6dp"
            android:text=""
            android:textColor="#CCFFFFFF"
            android:textSize="10sp" />

        <TextView
            android:id="@+id/widget_btn_refresh"
            android:layout_width="wrap_content"
            android:layout_height="wrap_content"
            android:paddingStart="6dp"
            android:paddingEnd="4dp"
            android:text="↻"
            android:textColor="#E5C158"
            android:textSize="15sp"
            android:textStyle="bold" />
    </LinearLayout>

    <LinearLayout
        android:id="@+id/widget_ayah_box"
        android:layout_width="match_parent"
        android:layout_height="0dp"
        android:layout_weight="1"
        android:gravity="center"
        android:orientation="vertical"
        android:paddingTop="3dp"
        android:paddingBottom="2dp">

        <TextView
            android:id="@+id/widget_ayah_text"
            android:layout_width="match_parent"
            android:layout_height="wrap_content"
            android:ellipsize="end"
            android:gravity="center"
            android:maxLines="2"
            android:shadowColor="#55000000"
            android:shadowDx="0"
            android:shadowDy="1"
            android:shadowRadius="2"
            android:text="﴿أَلَا بِذِكْرِ اللَّهِ تَطْمَئِنُّ الْقُلُوبُ﴾"
            android:textColor="#FFFFFF"
            android:textSize="13.5sp"
            android:textStyle="bold" />

        <TextView
            android:id="@+id/widget_ayah_ref"
            android:layout_width="match_parent"
            android:layout_height="wrap_content"
            android:gravity="center"
            android:text="— الرعد: 28"
            android:textColor="#E5C158"
            android:textSize="10.5sp" />
    </LinearLayout>

    <LinearLayout
        android:id="@+id/widget_prayer_bar"
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:gravity="center"
        android:paddingTop="2dp">

        <TextView
            android:id="@+id/widget_prayer_text"
            android:layout_width="wrap_content"
            android:layout_height="wrap_content"
            android:ellipsize="end"
            android:maxLines="1"
            android:text=""
            android:textColor="#E5C158"
            android:textSize="11sp"
            android:textStyle="bold" />
    </LinearLayout>

    <LinearLayout
        android:id="@+id/widget_ramadan_bar"
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:gravity="center"
        android:orientation="horizontal"
        android:paddingTop="2dp"
        android:visibility="gone">

        <TextView
            android:id="@+id/widget_ramadan_label"
            android:layout_width="wrap_content"
            android:layout_height="wrap_content"
            android:maxLines="1"
            android:text=""
            android:textColor="#E5C158"
            android:textSize="11sp"
            android:textStyle="bold" />

        <Chronometer
            android:id="@+id/widget_ramadan_chrono"
            android:layout_width="wrap_content"
            android:layout_height="wrap_content"
            android:paddingStart="4dp"
            android:paddingEnd="2dp"
            android:textColor="#FFFFFF"
            android:textSize="11.5sp"
            android:textStyle="bold" />
    </LinearLayout>
</LinearLayout>
"""

widget_info_xml = """<?xml version="1.0" encoding="utf-8"?>
<appwidget-provider xmlns:android="http://schemas.android.com/apk/res/android"
    android:minWidth="220dp"
    android:minHeight="72dp"
    android:targetCellWidth="4"
    android:targetCellHeight="1"
    android:updatePeriodMillis="3600000"
    android:initialLayout="@layout/mushaf_widget_layout"
    android:resizeMode="horizontal|vertical"
    android:widgetCategory="home_screen|keyguard" />
"""

with open(os.path.join(res_dir, "drawable", "widget_bg.xml"), "w", encoding="utf-8") as f:
    f.write(widget_bg_xml)
with open(os.path.join(res_dir, "drawable", "widget_bg_transparent.xml"), "w", encoding="utf-8") as f:
    f.write(widget_bg_transparent_xml)
with open(os.path.join(res_dir, "layout", "mushaf_widget_layout.xml"), "w", encoding="utf-8") as f:
    f.write(widget_layout_xml)
with open(os.path.join(res_dir, "xml", "mushaf_widget_info.xml"), "w", encoding="utf-8") as f:
    f.write(widget_info_xml)

# 5. Patch AndroidManifest.xml with permissions & receivers
manifest_path = "android/app/src/main/AndroidManifest.xml"
if os.path.exists(manifest_path):
    with open(manifest_path, "r", encoding="utf-8") as f:
        mtxt = f.read()

    extra_perms = [
        '<uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>',
        '<uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>',
        '<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION"/>',
        '<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION"/>',
        '<uses-permission android:name="android.permission.VIBRATE"/>',
        '<uses-permission android:name="android.permission.WAKE_LOCK"/>',
    ]
    for p in extra_perms:
        if p not in mtxt:
            mtxt = mtxt.replace("<application", p + "\n    <application", 1)

    receivers_xml = """
        <receiver
            android:name=".WirdAlarmReceiver"
            android:exported="false">
            <intent-filter>
                <action android:name="android.intent.action.BOOT_COMPLETED" />
            </intent-filter>
        </receiver>

        <receiver
            android:name=".MushafWidgetProvider"
            android:exported="true"
            android:label="مصحف العابد">
            <intent-filter>
                <action android:name="android.appwidget.action.APPWIDGET_UPDATE" />
                <action android:name="com.alabad.mushaf.ACTION_WIDGET_NEXT_AYAH" />
            </intent-filter>
            <meta-data
                android:name="android.appwidget.provider"
                android:resource="@xml/mushaf_widget_info" />
        </receiver>
"""
    if "WirdAlarmReceiver" not in mtxt:
        mtxt = mtxt.replace("</application>", receivers_xml + "\n    </application>", 1)

    with open(manifest_path, "w", encoding="utf-8") as f:
        f.write(mtxt)

# 6. Write AdhanAlarmReceiver.kt, BgAudioControlReceiver.kt & App Shortcuts XML
bg_audio_receiver_kt = f"""package {pkg_name}

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class BgAudioControlReceiver : BroadcastReceiver() {{
    companion object {{
        const val ACTION_TOGGLE = "com.alabad.mushaf.ACTION_BG_AUDIO_TOGGLE"
        const val ACTION_STOP = "com.alabad.mushaf.ACTION_BG_AUDIO_STOP"
    }}

    override fun onReceive(context: Context, intent: Intent?) {{
        val act = intent?.action ?: return
        if (act == ACTION_TOGGLE) {{
            MainActivity.activeInstance?.dispatchBgAudioActionFromReceiver("toggle")
        }} else if (act == ACTION_STOP) {{
            MainActivity.activeInstance?.dispatchBgAudioActionFromReceiver("stop")
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? android.app.NotificationManager
            nm?.cancel(7720)
        }}
    }}
}}
"""

adhan_receiver_kt = f"""package {pkg_name}

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.VibrationEffect
import android.os.Vibrator
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.Calendar

class AdhanAlarmReceiver : BroadcastReceiver() {{
    companion object {{
        const val ACTION_PLAY_ADHAN = "com.alabad.mushaf.ACTION_PLAY_ADHAN"
        const val ACTION_STOP_ADHAN = "com.alabad.mushaf.ACTION_STOP_ADHAN"
        private const val CH_ID = "mushaf_adhan_alerts"
        private const val NOTIF_ID = 7801
        private var mediaPlayer: MediaPlayer? = null
        private val stopHandler = Handler(Looper.getMainLooper())
        private var stopRunnable: Runnable? = null
        private var fadeRunnable: Runnable? = null

        fun stopActivePlayback(context: Context) {{
            try {{
                stopRunnable?.let {{ stopHandler.removeCallbacks(it) }}
                stopRunnable = null
                fadeRunnable?.let {{ stopHandler.removeCallbacks(it) }}
                fadeRunnable = null
                mediaPlayer?.let {{
                    if (it.isPlaying) it.stop()
                    it.release()
                }}
                mediaPlayer = null
                val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
                nm?.cancel(NOTIF_ID)
            }} catch (_: Exception) {{}}
        }}

        fun scheduleAll(
            context: Context,
            enabled: Boolean,
            prayers: List<Map<String, Any>>,
            durationSec: Int,
            audioPath: String,
            volume: Float = 0.85f,
            vibrate: Boolean = true,
            fadeIn: Boolean = false
        ) {{
            val prefs = context.getSharedPreferences("mushaf_adhan_prefs", Context.MODE_PRIVATE)
            val arr = JSONArray()
            for (p in prayers) {{
                val o = JSONObject()
                o.put("name", (p["name"] as? String) ?: "الصلاة")
                o.put("hour", (p["hour"] as? Number)?.toInt() ?: 0)
                o.put("minute", (p["minute"] as? Number)?.toInt() ?: 0)
                o.put("enabled", (p["enabled"] as? Boolean) ?: false)
                arr.put(o)
            }}
            prefs.edit()
                .putBoolean("enabled", enabled)
                .putInt("duration_sec", durationSec)
                .putString("audio_path", audioPath)
                .putFloat("volume", volume.coerceIn(0f, 1f))
                .putBoolean("vibrate", vibrate)
                .putBoolean("fade_in", fadeIn)
                .putString("prayers_json", arr.toString())
                .apply()

            scheduleFromSaved(context)
        }}

        fun scheduleFromSaved(context: Context) {{
            val am = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
            for (i in 0..4) {{
                val cancelIntent = Intent(context, AdhanAlarmReceiver::class.java).apply {{
                    action = ACTION_PLAY_ADHAN
                }}
                val pi = PendingIntent.getBroadcast(
                    context, 8100 + i, cancelIntent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                )
                am.cancel(pi)
            }}
            val prefs = context.getSharedPreferences("mushaf_adhan_prefs", Context.MODE_PRIVATE)
            if (!prefs.getBoolean("enabled", false)) return
            val durationSec = prefs.getInt("duration_sec", 15)
            val audioPath = prefs.getString("audio_path", "") ?: ""
            val volume = prefs.getFloat("volume", 0.85f).coerceIn(0f, 1f)
            val vibrate = prefs.getBoolean("vibrate", true)
            val fadeIn = prefs.getBoolean("fade_in", false)
            val raw = prefs.getString("prayers_json", "[]") ?: "[]"
            val now = Calendar.getInstance()
            try {{
                val arr = JSONArray(raw)
                for (idx in 0 until minOf(arr.length(), 5)) {{
                    val item = arr.getJSONObject(idx)
                    if (!item.optBoolean("enabled", false)) continue
                    val name = item.optString("name", "الصلاة")
                    val hour = item.optInt("hour", -1)
                    val minute = item.optInt("minute", -1)
                    if (hour < 0 || minute < 0) continue
                    val cal = Calendar.getInstance().apply {{
                        set(Calendar.HOUR_OF_DAY, hour)
                        set(Calendar.MINUTE, minute)
                        set(Calendar.SECOND, 0)
                        set(Calendar.MILLISECOND, 0)
                        if (!after(now)) add(Calendar.DAY_OF_YEAR, 1)
                    }}
                    val intent = Intent(context, AdhanAlarmReceiver::class.java).apply {{
                        action = ACTION_PLAY_ADHAN
                        putExtra("prayer_name", name)
                        putExtra("duration_sec", durationSec)
                        putExtra("audio_path", audioPath)
                        putExtra("volume", volume)
                        putExtra("vibrate", vibrate)
                        putExtra("fade_in", fadeIn)
                    }}
                    val pi = PendingIntent.getBroadcast(
                        context, 8100 + idx, intent,
                        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                    )
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {{
                        am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, cal.timeInMillis, pi)
                    }} else {{
                        am.set(AlarmManager.RTC_WAKEUP, cal.timeInMillis, pi)
                    }}
                }}
            }} catch (_: Exception) {{}}
        }}
    }}

    override fun onReceive(context: Context, intent: Intent) {{
        if (intent.action == Intent.ACTION_BOOT_COMPLETED) {{
            scheduleFromSaved(context)
            return
        }}
        if (intent.action == ACTION_STOP_ADHAN) {{
            stopActivePlayback(context)
            return
        }}
        // إعادة جدولة تلقائية لليوم التالي
        scheduleFromSaved(context)

        val prayerName = intent.getStringExtra("prayer_name") ?: "الصلاة"
        val durationSec = intent.getIntExtra("duration_sec", 15)
        val audioPath = intent.getStringExtra("audio_path") ?: ""
        val volume = intent.getFloatExtra("volume", 0.85f).coerceIn(0f, 1f)
        val vibrate = intent.getBooleanExtra("vibrate", true)
        val fadeIn = intent.getBooleanExtra("fade_in", false)

        stopActivePlayback(context)
        if (vibrate) {{
            try {{
                @Suppress("DEPRECATION")
                val vib = context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
                if (vib != null && vib.hasVibrator()) {{
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {{
                        vib.vibrate(VibrationEffect.createWaveform(longArrayOf(0, 350, 200, 350), -1))
                    }} else {{
                        @Suppress("DEPRECATION")
                        vib.vibrate(longArrayOf(0, 350, 200, 350), -1)
                    }}
                }}
            }} catch (_: Exception) {{}}
        }}

        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
        if (nm != null) {{
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {{
                val ch = NotificationChannel(CH_ID, "تنبيهات الأذان", NotificationManager.IMPORTANCE_HIGH)
                nm.createNotificationChannel(ch)
            }}
            val stopIntent = Intent(context, AdhanAlarmReceiver::class.java).apply {{
                action = ACTION_STOP_ADHAN
            }}
            val stopPi = PendingIntent.getBroadcast(
                context, 7802, stopIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            val openIntent = Intent(context, MainActivity::class.java).apply {{
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }}
            val openPi = PendingIntent.getActivity(
                context, 7803, openIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            val b = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {{
                Notification.Builder(context, CH_ID)
            }} else {{
                @Suppress("DEPRECATION")
                Notification.Builder(context)
            }}
            @Suppress("DEPRECATION")
            val notif = b
                .setSmallIcon(context.applicationInfo.icon)
                .setContentTitle("حان الآن موعد أذان $prayerName")
                .setContentText("مصحف العابد • اضغط لإيقاف الأذان")
                .setAutoCancel(true)
                .setContentIntent(openPi)
                .addAction(0, "إيقاف الأذان", stopPi)
                .build()
            nm.notify(NOTIF_ID, notif)
        }}

        if (volume > 0.01f) {{
            try {{
                val mp = MediaPlayer()
                mp.setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_ALARM)
                        .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                        .build()
                )
                val f = if (audioPath.isNotEmpty()) File(audioPath) else null
                if (f != null && f.exists() && f.length() > 1024) {{
                    mp.setDataSource(f.absolutePath)
                }} else {{
                    val uri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
                    if (uri != null) {{
                        mp.setDataSource(context, uri)
                    }}
                }}
                val initialVol = if (fadeIn) (volume * 0.10f).coerceAtLeast(0.05f) else volume
                mp.setVolume(initialVol, initialVol)
                mp.setOnCompletionListener {{ stopActivePlayback(context) }}
                mp.prepare()
                mp.start()
                mediaPlayer = mp
                if (fadeIn && volume > initialVol) {{
                    val totalSteps = 24
                    var step = 1
                    val fader = object : Runnable {{
                        override fun run() {{
                            val player = mediaPlayer ?: return
                            try {{
                                if (!player.isPlaying) return
                                val frac = step.toFloat() / totalSteps.toFloat()
                                val cur = initialVol + (volume - initialVol) * frac
                                player.setVolume(cur, cur)
                                step++
                                if (step <= totalSteps) {{
                                    stopHandler.postDelayed(this, 500L)
                                }}
                            }} catch (_: Exception) {{}}
                        }}
                    }}
                    fadeRunnable = fader
                    stopHandler.postDelayed(fader, 500L)
                }}
                if (durationSec > 0) {{
                    val r = Runnable {{ stopActivePlayback(context) }}
                    stopRunnable = r
                    stopHandler.postDelayed(r, durationSec * 1000L)
                }}
            }} catch (_: Exception) {{}}
        }}
    }}
}}
"""

daily_reminders_kt = f"""package {pkg_name}

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar

class DailyRemindersReceiver : BroadcastReceiver() {{
    companion object {{
        const val ACTION_DAILY_REMINDER = "com.alabad.mushaf.ACTION_DAILY_REMINDER"
        const val ACTION_CUSTOM_ALARM = "com.alabad.mushaf.ACTION_CUSTOM_ALARM"
        const val ACTION_ALARM_STOP = "com.alabad.mushaf.ACTION_ALARM_STOP"
        const val ACTION_ALARM_SNOOZE = "com.alabad.mushaf.ACTION_ALARM_SNOOZE"
        private const val CH_ID = "mushaf_daily_reminders"

        fun scheduleAll(context: Context, reminders: List<Map<String, Any>>) {{
            val prefs = context.getSharedPreferences("mushaf_daily_reminders_prefs", Context.MODE_PRIVATE)
            val arr = JSONArray()
            for (r in reminders) {{
                val o = JSONObject()
                o.put("id", (r["id"] as? Number)?.toInt() ?: 0)
                o.put("title", (r["title"] as? String) ?: "مصحف العابد")
                o.put("body", (r["body"] as? String) ?: "")
                o.put("hour", (r["hour"] as? Number)?.toInt() ?: 8)
                o.put("minute", (r["minute"] as? Number)?.toInt() ?: 0)
                o.put("weekday", (r["weekday"] as? Number)?.toInt() ?: 0)
                o.put("epochMs", (r["epochMs"] as? Number)?.toLong() ?: 0L)
                o.put("targetPage", (r["targetPage"] as? Number)?.toInt() ?: 0)
                o.put("shortcut", (r["shortcut"] as? String) ?: "")
                arr.put(o)
            }}
            prefs.edit().putString("reminders_json", arr.toString()).apply()
            scheduleFromSaved(context)
        }}

        fun scheduleFromSaved(context: Context) {{
            val am = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
            for (code in 9100..9130) {{
                val cancelIntent = Intent(context, DailyRemindersReceiver::class.java).apply {{
                    action = ACTION_DAILY_REMINDER
                }}
                val pi = PendingIntent.getBroadcast(
                    context, code, cancelIntent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                )
                am.cancel(pi)
            }}
            val prefs = context.getSharedPreferences("mushaf_daily_reminders_prefs", Context.MODE_PRIVATE)
            val raw = prefs.getString("reminders_json", "[]") ?: "[]"
            val now = Calendar.getInstance()
            try {{
                val arr = JSONArray(raw)
                for (i in 0 until minOf(arr.length(), 30)) {{
                    val o = arr.getJSONObject(i)
                    val id = o.optInt("id", 9100 + i)
                    val title = o.optString("title", "مصحف العابد")
                    val body = o.optString("body", "")
                    val hour = o.optInt("hour", 8)
                    val minute = o.optInt("minute", 0)
                    val weekday = o.optInt("weekday", 0) // 0=daily, 1=Sun..7=Sat (Calendar constants)
                    val epochMs = o.optLong("epochMs", 0L)
                    val targetPage = o.optInt("targetPage", 0)
                    val shortcut = o.optString("shortcut", "")

                    val triggerMs: Long = if (epochMs > now.timeInMillis) {{
                        epochMs
                    }} else if (epochMs > 0L) {{
                        continue
                    }} else {{
                        val cal = Calendar.getInstance().apply {{
                            set(Calendar.HOUR_OF_DAY, hour)
                            set(Calendar.MINUTE, minute)
                            set(Calendar.SECOND, 0)
                            set(Calendar.MILLISECOND, 0)
                            if (weekday in 1..7) {{
                                set(Calendar.DAY_OF_WEEK, weekday)
                                if (!after(now)) add(Calendar.WEEK_OF_YEAR, 1)
                            }} else {{
                                if (!after(now)) add(Calendar.DAY_OF_YEAR, 1)
                            }}
                        }}
                        cal.timeInMillis
                    }}

                    val intent = Intent(context, DailyRemindersReceiver::class.java).apply {{
                        action = ACTION_DAILY_REMINDER
                        putExtra("rem_id", id)
                        putExtra("rem_title", title)
                        putExtra("rem_body", body)
                        putExtra("target_page", targetPage)
                        putExtra("shortcut", shortcut)
                    }}
                    val pi = PendingIntent.getBroadcast(
                        context, id, intent,
                        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                    )
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {{
                        am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerMs, pi)
                    }} else {{
                        am.set(AlarmManager.RTC_WAKEUP, triggerMs, pi)
                    }}
                }}
            }} catch (_: Exception) {{}}
        }}
        fun scheduleCustomAlarms(context: Context, alarmsJson: String) {{
            val prefs = context.getSharedPreferences("mushaf_daily_reminders_prefs", Context.MODE_PRIVATE)
            prefs.edit().putString("custom_alarms_json", alarmsJson).apply()
            scheduleCustomFromSaved(context)
        }}

        fun scheduleCustomFromSaved(context: Context) {{
            val am = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
            for (code in 9200..9220) {{
                val ci = Intent(context, DailyRemindersReceiver::class.java).apply {{ action = ACTION_CUSTOM_ALARM }}
                val pi = PendingIntent.getBroadcast(context, code, ci, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
                am.cancel(pi)
            }}
            val prefs = context.getSharedPreferences("mushaf_daily_reminders_prefs", Context.MODE_PRIVATE)
            val raw = prefs.getString("custom_alarms_json", "[]") ?: "[]"
            val now = Calendar.getInstance()
            try {{
                val arr = JSONArray(raw)
                for (i in 0 until minOf(arr.length(), 20)) {{
                    val o = arr.getJSONObject(i)
                    if (!o.optBoolean("enabled", true)) continue
                    val id = 9200 + i
                    val label = o.optString("label", "منبّه مصحف العابد")
                    val hour = o.optInt("hour", 6)
                    val minute = o.optInt("minute", 0)
                    val cal = Calendar.getInstance().apply {{
                        set(Calendar.HOUR_OF_DAY, hour)
                        set(Calendar.MINUTE, minute)
                        set(Calendar.SECOND, 0)
                        set(Calendar.MILLISECOND, 0)
                        if (!after(now)) add(Calendar.DAY_OF_YEAR, 1)
                    }}
                    val intent = Intent(context, DailyRemindersReceiver::class.java).apply {{
                        action = ACTION_CUSTOM_ALARM
                        putExtra("rem_id", id)
                        putExtra("rem_title", label)
                        putExtra("rem_body", "حان موعد: $label")
                    }}
                    val pi = PendingIntent.getBroadcast(context, id, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {{
                        am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, cal.timeInMillis, pi)
                    }} else {{
                        am.setExact(AlarmManager.RTC_WAKEUP, cal.timeInMillis, pi)
                    }}
                }}
            }} catch (_: Exception) {{}}
        }}
    }}

    override fun onReceive(context: Context, intent: Intent) {{
        if (intent.action == Intent.ACTION_BOOT_COMPLETED) {{
            scheduleFromSaved(context)
            scheduleCustomFromSaved(context)
            return
        }}
        val nmQuick = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
        if (intent.action == ACTION_ALARM_STOP) {{
            nmQuick?.cancel(intent.getIntExtra("rem_id", 9200))
            return
        }}
        if (intent.action == ACTION_ALARM_SNOOZE) {{
            val id = intent.getIntExtra("rem_id", 9200)
            val title = intent.getStringExtra("rem_title") ?: "منبّه مصحف العابد"
            nmQuick?.cancel(id)
            val am = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager
            if (am != null) {{
                val snzIntent = Intent(context, DailyRemindersReceiver::class.java).apply {{
                    action = ACTION_CUSTOM_ALARM
                    putExtra("rem_id", id)
                    putExtra("rem_title", title)
                    putExtra("rem_body", "غفوة منبّه: $title")
                }}
                val snzPi = PendingIntent.getBroadcast(context, id + 300, snzIntent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
                val trigger = System.currentTimeMillis() + 10L * 60L * 1000L
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {{
                    am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, trigger, snzPi)
                }} else {{
                    am.setExact(AlarmManager.RTC_WAKEUP, trigger, snzPi)
                }}
            }}
            return
        }}
        if (intent.action == ACTION_CUSTOM_ALARM) {{
            scheduleCustomFromSaved(context)
        }} else {{
            scheduleFromSaved(context)
        }}
        val id = intent.getIntExtra("rem_id", 9100)
        val title = intent.getStringExtra("rem_title") ?: "مصحف العابد"
        val body = intent.getStringExtra("rem_body") ?: ""
        val targetPage = intent.getIntExtra("target_page", 0)
        val shortcut = intent.getStringExtra("shortcut") ?: ""

        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {{
            val ch = NotificationChannel(CH_ID, "التذكيرات الإسلامية", NotificationManager.IMPORTANCE_DEFAULT)
            nm.createNotificationChannel(ch)
        }}
        val openIntent = Intent(context, MainActivity::class.java).apply {{
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            if (targetPage in 1..604) putExtra("open_wird_page", targetPage)
            if (shortcut.isNotEmpty()) putExtra("open_shortcut", shortcut)
        }}
        val pi = PendingIntent.getActivity(
            context, id + 500, openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val b = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {{
            Notification.Builder(context, CH_ID)
        }} else {{
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }}
        @Suppress("DEPRECATION")
        b.setSmallIcon(context.applicationInfo.icon)
            .setContentTitle(title)
            .setContentText(body)
            .setAutoCancel(true)
            .setContentIntent(pi)
        if (intent.action == ACTION_CUSTOM_ALARM) {{
            val stopIntent = Intent(context, DailyRemindersReceiver::class.java).apply {{
                action = ACTION_ALARM_STOP
                putExtra("rem_id", id)
            }}
            val stopPi = PendingIntent.getBroadcast(context, id + 100, stopIntent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            val snzIntent = Intent(context, DailyRemindersReceiver::class.java).apply {{
                action = ACTION_ALARM_SNOOZE
                putExtra("rem_id", id)
                putExtra("rem_title", title)
            }}
            val snzPi = PendingIntent.getBroadcast(context, id + 200, snzIntent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            b.addAction(0, "إيقاف", stopPi)
            b.addAction(0, "غفوة 10 د", snzPi)
        }}
        @Suppress("DEPRECATION")
        val notif = b.build()
        nm.notify(id, notif)
    }}
}}
"""
with open(os.path.join(os.path.dirname(kt_path), "DailyRemindersReceiver.kt"), "w", encoding="utf-8") as f:
    f.write(daily_reminders_kt)

with open(os.path.join(os.path.dirname(kt_path), "BgAudioControlReceiver.kt"), "w", encoding="utf-8") as f:
    f.write(bg_audio_receiver_kt)
os.makedirs(os.path.join(res_dir, "values"), exist_ok=True)
shortcuts_strings_xml = """<?xml version="1.0" encoding="utf-8"?>
<resources>
    <string name="shortcut_continue_short">متابعة القراءة</string>
    <string name="shortcut_continue_long">متابعة القراءة في مصحف العابد</string>
    <string name="shortcut_adhkar_short">الأذكار</string>
    <string name="shortcut_adhkar_long">أذكار الصباح والمساء وحصن المسلم</string>
    <string name="shortcut_prayer_short">المسبحة والصلاة</string>
    <string name="shortcut_prayer_long">المسبحة والقبلة ومواقيت الصلاة</string>
</resources>
"""
with open(os.path.join(res_dir, "values", "mushaf_shortcuts_strings.xml"), "w", encoding="utf-8") as f:
    f.write(shortcuts_strings_xml)

shortcuts_xml = f"""<?xml version="1.0" encoding="utf-8"?>
<shortcuts xmlns:android="http://schemas.android.com/apk/res/android">
    <shortcut
        android:shortcutId="shortcut_continue"
        android:enabled="true"
        android:icon="@mipmap/ic_launcher"
        android:shortcutShortLabel="@string/shortcut_continue_short"
        android:shortcutLongLabel="@string/shortcut_continue_long">
        <intent
            android:action="android.intent.action.VIEW"
            android:targetPackage="{pkg_name}"
            android:targetClass="{pkg_name}.MainActivity">
            <extra android:name="mushaf_shortcut" android:value="continue" />
        </intent>
    </shortcut>
    <shortcut
        android:shortcutId="shortcut_adhkar"
        android:enabled="true"
        android:icon="@mipmap/ic_launcher"
        android:shortcutShortLabel="@string/shortcut_adhkar_short"
        android:shortcutLongLabel="@string/shortcut_adhkar_long">
        <intent
            android:action="android.intent.action.VIEW"
            android:targetPackage="{pkg_name}"
            android:targetClass="{pkg_name}.MainActivity">
            <extra android:name="mushaf_shortcut" android:value="adhkar" />
        </intent>
    </shortcut>
    <shortcut
        android:shortcutId="shortcut_prayer"
        android:enabled="true"
        android:icon="@mipmap/ic_launcher"
        android:shortcutShortLabel="@string/shortcut_prayer_short"
        android:shortcutLongLabel="@string/shortcut_prayer_long">
        <intent
            android:action="android.intent.action.VIEW"
            android:targetPackage="{pkg_name}"
            android:targetClass="{pkg_name}.MainActivity">
            <extra android:name="mushaf_shortcut" android:value="prayer" />
        </intent>
    </shortcut>
</shortcuts>
"""

with open(os.path.join(os.path.dirname(kt_path), "AdhanAlarmReceiver.kt"), "w", encoding="utf-8") as f:
    f.write(adhan_receiver_kt)
with open(os.path.join(res_dir, "xml", "shortcuts.xml"), "w", encoding="utf-8") as f:
    f.write(shortcuts_xml)

if os.path.exists(manifest_path):
    with open(manifest_path, "r", encoding="utf-8") as f:
        mtxt = f.read()
    if "AdhanAlarmReceiver" not in mtxt:
        mtxt = mtxt.replace(
            "</application>",
            """        <receiver android:name=".AdhanAlarmReceiver" android:exported="false">
            <intent-filter>
                <action android:name="com.alabad.mushaf.ACTION_PLAY_ADHAN" />
                <action android:name="com.alabad.mushaf.ACTION_STOP_ADHAN" />
                <action android:name="android.intent.action.BOOT_COMPLETED" />
            </intent-filter>
        </receiver>
        <receiver android:name=".BgAudioControlReceiver" android:exported="false">
            <intent-filter>
                <action android:name="com.alabad.mushaf.ACTION_BG_AUDIO_TOGGLE" />
                <action android:name="com.alabad.mushaf.ACTION_BG_AUDIO_STOP" />
            </intent-filter>
        </receiver>
        <receiver android:name=".DailyRemindersReceiver" android:exported="false">
            <intent-filter>
                <action android:name="com.alabad.mushaf.ACTION_DAILY_REMINDER" />
                <action android:name="android.intent.action.BOOT_COMPLETED" />
            </intent-filter>
        </receiver>
    </application>""",
            1,
        )
    if "android.app.shortcuts" not in mtxt:
        mtxt = mtxt.replace(
            "</activity>",
            """            <meta-data android:name="android.app.shortcuts" android:resource="@xml/shortcuts" />
        </activity>""",
            1,
        )
    with open(manifest_path, "w", encoding="utf-8") as f:
        f.write(mtxt)

print(f"Patched {kt_path} + WirdAlarmReceiver + Compact Transparent Adaptive MushafWidgetProvider + AndroidManifest.")
