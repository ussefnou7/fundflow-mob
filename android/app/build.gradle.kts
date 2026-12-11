import java.util.Properties
import java.util.Base64
import java.net.URI

plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    // END: FlutterFire Configuration
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val signingProperties = Properties()
val signingFile = rootProject.file("key.properties")
if (signingFile.exists()) signingFile.inputStream().use { signingProperties.load(it) }
gradle.taskGraph.whenReady {
    if (allTasks.any { it.name.contains("release", ignoreCase = true) }) {
        if (listOf("storeFile", "storePassword", "keyAlias", "keyPassword").any { signingProperties.getProperty(it).isNullOrBlank() }) {
            throw GradleException("Release signing requires android/key.properties; debug signing is never used for release.")
        }
        val defines = (project.findProperty("dart-defines") as? String).orEmpty().split(",")
            .filter { it.isNotBlank() }.map { String(Base64.getDecoder().decode(it)) }
        // Without API_BASE_URL a release build talks to AppConfig.productionUrl;
        // an override must still be HTTPS.
        val api = defines.firstOrNull { it.startsWith("API_BASE_URL=") }?.substringAfter("=")
        val uri = api?.let { URI(it) }
        if (uri != null && (uri.scheme != "https" || uri.host.isNullOrBlank() || uri.userInfo != null)) {
            throw GradleException("Release API_BASE_URL must be https://<host> without credentials")
        }
    }
}

android {
    namespace = "com.monetizer.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "com.monetizer.app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["appLabel"] = "Monetizer"
    }

    signingConfigs {
        create("release") {
            if (signingFile.exists()) {
                storeFile = rootProject.file(signingProperties.getProperty("storeFile"))
                storePassword = signingProperties.getProperty("storePassword")
                keyAlias = signingProperties.getProperty("keyAlias")
                keyPassword = signingProperties.getProperty("keyPassword")
            }
        }
    }
    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
        }
        // Debug and profile install as a separate app (com.monetizer.app.dev,
        // "Monetizer Dev"), so a test build sits next to the Google Play copy
        // on the same phone instead of clashing with it.
        debug {
            applicationIdSuffix = ".dev"
            versionNameSuffix = "-dev"
            manifestPlaceholders["appLabel"] = "Monetizer Dev"
        }
        getByName("profile") {
            applicationIdSuffix = ".dev"
            versionNameSuffix = "-dev"
            manifestPlaceholders["appLabel"] = "Monetizer Dev"
        }
    }
}

// google-services.json only registers com.monetizer.app, so the plugin would
// fail the .dev variants. Firebase is initialised from DefaultFirebaseOptions in
// Dart, so those variants do not need the generated resources. If a
// com.monetizer.app.dev app is ever registered in Firebase, drop its json into
// android/app/src/debug/ and remove this block.
tasks.matching { it.name == "processDebugGoogleServices" || it.name == "processProfileGoogleServices" }
    .configureEach { enabled = false }

flutter {
    source = "../.."
}

dependencies {
    // HR site watch (sitewatch/): geofences and readings with the app closed.
    implementation("com.google.android.gms:play-services-location:21.3.0")
    implementation("androidx.core:core-ktx:1.13.1")
}
