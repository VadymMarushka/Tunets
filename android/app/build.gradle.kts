import java.util.Properties

plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    id("com.google.firebase.crashlytics")
    // END: FlutterFire Configuration
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing key (LR7). Locally: android/key.properties (not in git,
// see docs/LR7-SETUP.md); in CI the workflow writes it from GitHub Secrets.
// Without the file, release builds are signed with the debug key.
val keystoreProperties = Properties().apply {
    val file = rootProject.file("key.properties")
    if (file.exists()) file.inputStream().use { load(it) }
}
val hasReleaseKey = keystoreProperties.getProperty("storeFile") != null

android {
    namespace = "ua.lpnu.tunets"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "ua.lpnu.tunets"
        // Android 10+ (LR2 spec); sentry_flutter needs at least 26.
        minSdk = 29
        targetSdk = flutter.targetSdkVersion
        // From pubspec.yaml (version: 1.0.0+1).
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // Two configurations of the same app (LR7, task 1):
    //   flutter run --flavor dev  --dart-define-from-file=env/dev.json  ...
    //   flutter run --flavor prod --dart-define-from-file=env/prod.json ...
    // dev has its own application ID, name and icon, so both can be
    // installed on one phone. Both use the same Firebase project
    // (google-services.json has an entry for each application ID).
    buildFeatures {
        // resValue (app_name per flavor) is off by default since AGP 9.
        resValues = true
    }
    flavorDimensions += "environment"
    productFlavors {
        create("dev") {
            dimension = "environment"
            applicationIdSuffix = ".dev"
            versionNameSuffix = "-dev"
            resValue("string", "app_name", "Tunets Dev")
        }
        create("prod") {
            dimension = "environment"
            resValue("string", "app_name", "Tunets")
        }
    }

    signingConfigs {
        if (hasReleaseKey) {
            create("release") {
                storeFile = rootProject.file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (hasReleaseKey) "release" else "debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
