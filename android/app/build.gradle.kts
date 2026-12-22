import java.util.Properties
import java.io.FileInputStream
import java.util.Base64

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
val hasReleaseKeystore = keystorePropertiesFile.exists()
if (hasReleaseKeystore) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

android {
    namespace = "com.inventq.mobile_app"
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
        applicationId = "com.inventq.mobile_app"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName

        // Parse --dart-define values (APP_ENV / optional APP_NAME) to set the APK launcher name.
        val dartDefines = mutableMapOf<String, String>()
        val rawDefines = project.findProperty("dart-defines")?.toString().orEmpty()
        if (rawDefines.isNotEmpty()) {
            rawDefines.split(",").forEach { encoded ->
                val decoded = String(Base64.getDecoder().decode(encoded), Charsets.UTF_8)
                val pair = decoded.split("=", limit = 2)
                if (pair.size == 2) {
                    dartDefines[pair[0].trim()] = pair[1].trim()
                }
            }
        }
        val appEnv = dartDefines["APP_ENV"]?.lowercase() ?: "local"
        val defaultAppName = when (appEnv) {
            "prod", "production" -> "inventQ"
            "dev", "development" -> "inventQ Dev"
            "test", "staging" -> "inventQ Test"
            else -> "inventQ Local"
        }
        manifestPlaceholders["appName"] = dartDefines["APP_NAME"]?.takeIf { it.isNotBlank() } ?: defaultAppName
    }

    signingConfigs {
        if (hasReleaseKeystore) {
            create("release") {
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasReleaseKeystore) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
            isMinifyEnabled = false
            isShrinkResources = false
        }
    }
}

flutter {
    source = "../.."
}
