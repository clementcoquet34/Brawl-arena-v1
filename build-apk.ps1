# ============================================================
# Brawl Arena - Build APK depuis index.html (PowerShell)
# Place ce script a cote de index.html, puis lance :
#   powershell -ExecutionPolicy Bypass -File .\build-apk.ps1
# Prerequis : Java JDK 17+ installe (java -version doit marcher)
# ============================================================
$ErrorActionPreference = 'Stop'

$HtmlFile   = Join-Path $PSScriptRoot 'index.html'
$WorkDir    = Join-Path $PSScriptRoot 'apk-build'
$SdkDir     = Join-Path $WorkDir 'android-sdk'
$GradleDir  = Join-Path $WorkDir 'gradle-8.7'
$ProjectDir = Join-Path $WorkDir 'BrawlApk'

if (-not (Get-Command java -ErrorAction SilentlyContinue)) {
    throw "Java introuvable. Installe un JDK 17+ depuis https://adoptium.net/ ou avec : winget install --id Eclipse.Adoptium.JDK.17 -e"
}
if (-not (Test-Path $HtmlFile)) { throw "index.html introuvable : $HtmlFile" }
New-Item -ItemType Directory -Force -Path $WorkDir | Out-Null

# ---------- 1. Android command-line tools ----------
$sdkmanager = Join-Path $SdkDir 'cmdline-tools\latest\bin\sdkmanager.bat'
if (-not (Test-Path $sdkmanager)) {
    Write-Host "==> Telechargement Android command-line tools..."
    $toolsZip = Join-Path $WorkDir 'cmdline-tools.zip'
    Invoke-WebRequest "https://dl.google.com/android/repository/commandlinetools-win-11076708_latest.zip" -OutFile $toolsZip
    Expand-Archive $toolsZip -DestinationPath $WorkDir -Force
    $tmp = Join-Path $WorkDir 'cmdline-tools'
    New-Item -ItemType Directory -Force -Path (Join-Path $SdkDir 'cmdline-tools') | Out-Null
    Move-Item $tmp (Join-Path $SdkDir 'cmdline-tools\latest') -Force
}

Write-Host "==> Installation des packages SDK (plusieurs minutes la premiere fois)..."
& $sdkmanager --licenses | Out-Null
& $sdkmanager "platform-tools" "platforms;android-34" "build-tools;34.0.0" | Out-Null

# ---------- 2. Gradle ----------
if (-not (Test-Path (Join-Path $GradleDir 'bin\gradle.bat'))) {
    Write-Host "==> Telechargement Gradle..."
    $gradleZip = Join-Path $WorkDir 'gradle.zip'
    Invoke-WebRequest "https://services.gradle.org/distributions/gradle-8.7-bin.zip" -OutFile $gradleZip
    Expand-Archive $gradleZip -DestinationPath $WorkDir -Force
}

# ---------- 3. Projet Android (WebView) ----------
Write-Host "==> Generation du projet..."
$appDir = Join-Path $ProjectDir 'app'
New-Item -ItemType Directory -Force -Path (Join-Path $appDir 'src\main\java\com\example\brawlapk') | Out-Null
New-Item -ItemType Directory -Force -Path (Join-Path $appDir 'src\main\assets') | Out-Null
Copy-Item $HtmlFile (Join-Path $appDir 'src\main\assets\index.html') -Force

@"
pluginManagement { repositories { google(); mavenCentral(); gradlePluginPortal() } }
rootProject.name = "BrawlApk"
include ':app'
"@ | Set-Content (Join-Path $ProjectDir 'settings.gradle')

@"
plugins { id 'com.android.application' version '8.5.2' apply false }
"@ | Set-Content (Join-Path $ProjectDir 'build.gradle')

@"
android.useAndroidX=false
org.gradle.jvmargs=-Xmx2g
"@ | Set-Content (Join-Path $ProjectDir 'gradle.properties')

@"
plugins { id 'com.android.application' }
android {
    namespace 'com.example.brawlapk'
    compileSdk 34
    defaultConfig {
        applicationId 'com.example.brawlapk'
        minSdk 24
        targetSdk 34
        versionCode 1
        versionName '1.0'
    }
}
"@ | Set-Content (Join-Path $appDir 'build.gradle')

@"
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <application android:allowBackup="true" android:label="Brawl Arena"
        android:theme="@android:style/Theme.Material.NoActionBar">
        <activity android:name=".MainActivity" android:exported="true">
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>
    </application>
</manifest>
"@ | Set-Content (Join-Path $appDir 'src\main\AndroidManifest.xml')

@"
package com.example.brawlapk;
import android.app.Activity;
import android.os.Bundle;
import android.webkit.WebView;
import android.webkit.WebSettings;
public class MainActivity extends Activity {
    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        WebView web = new WebView(this);
        WebSettings s = web.getSettings();
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true);
        web.loadUrl("file:///android_asset/index.html");
        setContentView(web);
    }
}
"@ | Set-Content (Join-Path $appDir 'src\main\java\com\example\brawlapk\MainActivity.java')

# ---------- 4. Build ----------
Write-Host "==> Build de l'APK..."
$env:ANDROID_HOME = $SdkDir
& (Join-Path $GradleDir 'bin\gradle.bat') -p $ProjectDir assembleDebug

$Apk = Join-Path $appDir 'build\outputs\apk\debug\app-debug.apk'
if (Test-Path $Apk) {
    Write-Host "`n==> APK genere : $Apk" -ForegroundColor Green
} else {
    throw "Echec du build. APK introuvable."
}
