mkdir -p app/src/main/java/com/syaff/ghost app/src/main/res/xml app/src/main/res/values
cat > settings.gradle.kts <<'EOF'
pluginManagement { repositories { google(); mavenCentral(); gradlePluginPortal() } }
dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories { google(); mavenCentral() }
}
rootProject.name = "SyaffGhost"
include(":app")
EOF
cat > build.gradle.kts <<'EOF'
plugins {
    id("com.android.application") version "8.7.3" apply false
    id("org.jetbrains.kotlin.android") version "2.0.21" apply false
}
EOF
cat > gradle.properties <<'EOF'
org.gradle.jvmargs=-Xmx2g -Dfile.encoding=UTF-8
android.useAndroidX=true
kotlin.code.style=official
EOF
cat > app/build.gradle.kts <<'EOF'
plugins { id("com.android.application"); id("org.jetbrains.kotlin.android") }
android {
    namespace = "com.syaff.ghost"; compileSdk = 35
    defaultConfig { applicationId = "com.syaff.ghost"; minSdk = 26; targetSdk = 35; versionCode = 1; versionName = "2.0.0" }
    compileOptions { sourceCompatibility = JavaVersion.VERSION_17; targetCompatibility = JavaVersion.VERSION_17 }
    kotlinOptions { jvmTarget = "17" }
    buildTypes {
        getByName("release") {
            isMinifyEnabled = false
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}
dependencies {}
EOF
cat > app/src/main/AndroidManifest.xml <<'EOF'
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <uses-permission android:name="android.permission.INTERNET" />
    <uses-permission android:name="android.permission.SYSTEM_ALERT_WINDOW" />
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE" />
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS" />
    <application android:label="SyaffGhost" android:icon="@android:drawable/sym_def_app_icon" android:theme="@style/AppTheme">
        <activity android:name=".MainActivity" android:exported="true">
            <intent-filter>
                <action android:name="android.intent.action.MAIN" /><category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>
        <service android:name=".ReaderService" android:permission="android.permission.BIND_ACCESSIBILITY_SERVICE" android:exported="true" android:label="SyaffGhost">
            <intent-filter><action android:name="android.accessibilityservice.AccessibilityService" /></intent-filter>
            <meta-data android:name="android.accessibilityservice" android:resource="@xml/service_config" />
        </service>
        <service android:name=".OverlayService" android:exported="false" />
    </application>
</manifest>
EOF
cat > app/src/main/res/xml/service_config.xml <<'EOF'
<accessibility-service xmlns:android="http://schemas.android.com/apk/res/android"
    android:accessibilityEventTypes="typeWindowStateChanged|typeWindowContentChanged|typeViewScrolled"
    android:accessibilityFeedbackType="feedbackGeneric" android:accessibilityFlags="flagRetrieveInteractiveWindows"
    android:canRetrieveWindowContent="true" android:notificationTimeout="200" />
EOF
cat > app/src/main/res/values/styles.xml <<'EOF'
<resources><style name="AppTheme" parent="android:style/Theme.Material.NoActionBar"><item name="android:fontFamily">sans</item><item name="android:colorAccent">#B7A6FF</item><item name="android:statusBarColor">#101114</item></style></resources>
EOF
cat > app/src/main/java/com/syaff/ghost/Main.kt <<'KOT_EOF'
package com.syaff.ghost

import android.Manifest
import android.accessibilityservice.AccessibilityService
import android.app.Activity
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.drawable.GradientDrawable
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.IBinder
import android.provider.Settings
import android.text.InputType
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.view.WindowManager
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import android.widget.Button
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.TextView
import android.widget.Toast
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.nio.charset.StandardCharsets
import java.util.concurrent.Executors

class MainActivity : Activity() {
    private lateinit var api: EditText
    private lateinit var model: EditText
    private lateinit var status: TextView

    override fun onCreate(s: Bundle?) {
        super.onCreate(s)
        val root = LinearLayout(this).apply { 
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(Color.rgb(16,17,20))
            setPadding(dp(20), dp(40), dp(20), dp(20)) 
        }
        root.addView(tv("SyaffGhost", 26f, Color.rgb(245,245,248), true))
        status = tv("", 13f, Color.rgb(171,173,183), false).apply { setPadding(0, dp(4), 0, dp(16)) }
        root.addView(status)
        
        val box = LinearLayout(this).apply { 
            orientation = LinearLayout.VERTICAL
            setPadding(dp(14),dp(14),dp(14),dp(14))
            background = GradientDrawable().apply { setColor(Color.rgb(29,30,35)); cornerRadius = dp(14).toFloat() } 
        }
        
        box.addView(tv("API KEY (Gemini/OpenAI)", 12f, Color.rgb(171,173,183), false))
        api = EditText(this).apply { 
            hint = "AIza... / sk-..."
            setTextColor(Color.rgb(245,245,248))
            inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_PASSWORD
            setText(prefs().getString("key", "")) 
        }
        box.addView(api)
        
        box.addView(tv("Model", 12f, Color.rgb(171,173,183), false).apply { setPadding(0, dp(10), 0, 0) })
        model = EditText(this).apply { 
            setTextColor(Color.rgb(245,245,248))
            setText(prefs().getString("model", "gemini-2.5-flash")) 
        }
        box.addView(model)
        
        box.addView(btn("Simpan") { 
            val k = api.text.toString().trim()
            if (k.length < 10) { Toast.makeText(this, "Key pendek", Toast.LENGTH_SHORT).show(); return@btn }
            prefs().edit().putString("key", k).putString("model", model.text.toString().trim()).apply()
            Toast.makeText(this, "Tersimpan", Toast.LENGTH_SHORT).show()
            refresh() 
        })
        
        box.addView(btn("1. Izin Overlay") { 
            if (!Settings.canDrawOverlays(this)) startActivity(Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:$packageName"))) 
        })
        
        box.addView(btn("2. Izin Auto-Read") { 
            startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)) 
        })
        
        box.addView(btn("3. Nyalakan") { 
            startService(Intent(this, OverlayService::class.java))
            Toast.makeText(this, "Nyala", Toast.LENGTH_SHORT).show() 
        })
        
        box.addView(btn("Matikan") { 
            stopService(Intent(this, OverlayService::class.java))
            OverlayService.update("") 
        })
        
        root.addView(box)
        setContentView(root)
        
        if (Build.VERSION.SDK_INT >= 33 && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1)
        }
    }

    override fun onResume() { super.onResume(); refresh() }
    
    private fun refresh() { 
        status.text = "overlay: " + (if (Settings.canDrawOverlays(this)) "✓" else "✗") + "   api key: " + (if (!prefs().getString("key", "").isNullOrBlank()) "✓" else "✗") 
    }
    
    private fun prefs() = getSharedPreferences("cfg", MODE_PRIVATE)
    
    private fun tv(s: String, sz: Float, c: Int, b: Boolean) = TextView(this).apply { 
        text = s; textSize = sz; setTextColor(c); if (b) setTypeface(typeface, android.graphics.Typeface.BOLD) 
    }
    
    private fun btn(l: String, f: () -> Unit) = Button(this).apply { 
        text = l; isAllCaps = false; setTextColor(Color.rgb(20,18,28))
        background = GradientDrawable().apply { setColor(Color.rgb(183,166,255)); cornerRadius = dp(10).toFloat() }
        setOnClickListener { f() }
        layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(48)).apply { topMargin = dp(8) } 
    }
    
    private fun dp(v: Int) = (v * resources.displayMetrics.density).toInt()
}

class ReaderService : AccessibilityService() {
    private val worker = Executors.newSingleThreadExecutor()
    private var last = ""
    private var lastAt = 0L
    
    override fun onAccessibilityEvent(e: AccessibilityEvent?) {
        val pkg = e?.packageName?.toString() ?: return
        if (pkg == packageName || pkg == "com.android.systemui") return
        if (System.currentTimeMillis() - lastAt < 2500) return
        val root = rootInActiveWindow ?: return
        val parts = mutableListOf<String>()
        collect(root, parts)
        val text = parts.joinToString("\n").trim()
        
        if (text.length < 40 || text == last || (!text.contains("?") && !Regex("(?i)\\b(soal|pertanyaan|jawab)\\b").containsMatchIn(text))) return
        
        last = text
        lastAt = System.currentTimeMillis()
        worker.execute { OverlayService.update(Ai.ask(this, text)) }
    }
    
    private fun collect(n: AccessibilityNodeInfo?, out: MutableList<String>) {
        if (n == null) return
        n.text?.toString()?.takeIf { it.isNotBlank() }?.let { out.add(it) }
        for (i in 0 until n.childCount) collect(n.getChild(i), out)
    }
    
    override fun onInterrupt() {}
}

class OverlayService : Service() {
    companion object { 
        @Volatile var inst: OverlayService? = null
        fun update(t: String) { inst?.setT(t) } 
    }
    
    private var tv: TextView? = null
    
    override fun onCreate() {
        super.onCreate()
        inst = this
        tv = TextView(this).apply { 
            setTextColor(Color.parseColor("#00FF6A"))
            setBackgroundColor(Color.parseColor("#AA000000"))
            textSize = 14f
            setPadding(20, 14, 20, 14)
            visibility = View.GONE 
        }
        
        val type = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY else WindowManager.LayoutParams.TYPE_PHONE
        
        val lp = WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT, 
            WindowManager.LayoutParams.WRAP_CONTENT, 
            type, 
            WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE or WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN, 
            PixelFormat.TRANSLUCENT
        ).apply { 
            gravity = Gravity.TOP or Gravity.START; x = 40; y = 140 
        }
        
        try { (getSystemService(WINDOW_SERVICE) as WindowManager).addView(tv, lp) } catch (_: Throwable) {}
    }
    
    private fun setT(t: String) { 
        tv?.post { tv?.text = t; tv?.visibility = if (t.isBlank()) View.GONE else View.VISIBLE } 
    }
    
    override fun onDestroy() { inst = null; super.onDestroy() }
    override fun onBind(i: Intent?): IBinder? = null
}

object Ai {
    fun ask(c: Context, q: String): String {
        val p = c.getSharedPreferences("cfg", Context.MODE_PRIVATE)
        val k = p.getString("key", "").orEmpty()
        val m = p.getString("model", "gemini-2.5-flash").orEmpty()
        if (k.isBlank()) return "⚠ API key kosong"
        
        val pr = "Jawab soal berikut. Pilihan ganda -> jawab \"A. <teks>\" singkat. Esai -> jawab padat 2 kalimat. Langsung jawaban.\n\nSOAL:\n$q"
        
        return try {
            val url = if (k.startsWith("sk-")) "https://api.openai.com/v1/responses" else "https://generativelanguage.googleapis.com/v1beta/models/$m:generateContent"
            val body = if (k.startsWith("sk-")) JSONObject().put("model", "gpt-4.1-mini").put("input", pr) else JSONObject().put("contents", JSONArray().put(JSONObject().put("role","user").put("parts", JSONArray().put(JSONObject().put("text", pr)))))
            
            val conn = (URL(url).openConnection() as HttpURLConnection).apply { 
                requestMethod = "POST"
                connectTimeout = 15000
                readTimeout = 45000
                doOutput = true
                setRequestProperty("Content-Type", "application/json")
                if (k.startsWith("sk-")) setRequestProperty("Authorization", "Bearer $k") else setRequestProperty("x-goog-api-key", k) 
            }
            
            conn.outputStream.use { it.write(body.toString().toByteArray(StandardCharsets.UTF_8)) }
            val code = conn.responseCode
            val st = if (code in 200..299) conn.inputStream else conn.errorStream
            val raw = st?.bufferedReader()?.use { it.readText() }.orEmpty()
            conn.disconnect()
            
            if (code !in 200..299) throw Exception("HTTP $code")
            val j = JSONObject(raw)
            
            if (k.startsWith("sk-")) j.optString("output_text") else j.optJSONArray("candidates")?.optJSONObject(0)?.optJSONObject("content")?.optJSONArray("parts")?.optJSONObject(0)?.optString("text").orEmpty()
        } catch (e: Exception) { "⚠ ${e.message}" }
    }
}
KOT_EOF
