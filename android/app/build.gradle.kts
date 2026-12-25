plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "local.samvahi.samvahi"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        minSdk = 26 // Android 8.0. Proposed; only Android 16 has been tested.
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    flavorDimensions += "environment"
    productFlavors {
        create("dev") {
            // Temporary: claims no domain. See docs/DECISIONS.md, S1-01.
            applicationId = "local.samvahi.dev"
            // Phone tests install beside the real development app, never over it: flutter ... --android-project-arg=sideApp=test
            (project.findProperty("sideApp") as String?)?.let { applicationIdSuffix = ".$it" }
            signingConfig = signingConfigs.getByName("debug")
        }
        create("prod") {
            // Preferred ID. Blocked below until samvahi.com is confirmed. Has no signing key on purpose.
            applicationId = "com.samvahi.app"
        }
    }
}

gradle.taskGraph.whenReady {
    val release = allTasks.any { it.project == project && Regex("(assemble|bundle|package)Prod.*").matches(it.name) }
    if (release && !project.hasProperty("domainConfirmed")) {
        throw GradleException("The prod build is blocked: ownership of samvahi.com and public release are not approved.")
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
