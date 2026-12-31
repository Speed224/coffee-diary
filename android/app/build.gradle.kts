plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing comes from the environment only (ADR-0032); without it the debug key is used.
val releaseKeystore = providers.environmentVariable("CD_KEYSTORE_PATH").orNull

android {
    namespace = "dev.speed224.coffeediary"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    androidResources {
        // SoundPool reads the timer sounds through openFd (ADR-0034).
        noCompress += "wav"
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "dev.speed224.coffeediary"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 26 // Android 8.0, see docs/PRODUCT.md
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (releaseKeystore != null) {
            create("release") {
                storeFile = file(releaseKeystore)
                storePassword = providers.environmentVariable("CD_KEYSTORE_PASSWORD").get()
                keyAlias = providers.environmentVariable("CD_KEY_ALIAS").get()
                keyPassword = providers.environmentVariable("CD_KEY_PASSWORD").get()
            }
        }
    }

    buildTypes {
        release {
            // Debug key unless CD_KEYSTORE_PATH is set (ADR-0032); the release workflow checks the certificate.
            signingConfig = signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
            // Play's native-symbols warning.
            ndk { debugSymbolLevel = "SYMBOL_TABLE" }
            // Keeps what R8 cannot see is used by reflection (ML Kit registrars).
            proguardFiles("proguard-rules.pro")
        }
    }
}

dependencies {
    // Bundled Latin text recognition model: works offline, without Play services (ADR-0023).
    implementation("com.google.mlkit:text-recognition:16.0.1")
    // Drive backup authorization (ADR-0037)
    implementation("com.google.android.gms:play-services-auth:22.0.0")
    // The native channels against real framework code, without a device (docs/TESTING.md). Never shipped.
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.robolectric:robolectric:4.18.1")
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
