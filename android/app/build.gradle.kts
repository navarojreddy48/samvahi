import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "local.samvahi.samvahi"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    buildFeatures {
        resValues = true // For the Firebase settings of the dev flavour, below.
    }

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

    // The release key and its password stay outside the project and the development folders.
    val releaseKeys = file(System.getenv("SAMVAHI_KEYS") ?: "${System.getProperty("user.home")}/SamvahiKeys/key.properties")
    if (releaseKeys.exists()) {
        val values = Properties().apply { releaseKeys.inputStream().use { load(it) } }
        signingConfigs.create("release") {
            storeFile = releaseKeys.resolveSibling(values.getProperty("storeFile"))
            storePassword = values.getProperty("password")
            keyAlias = "samvahi"
            keyPassword = values.getProperty("password")
        }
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
            // Permanent once anyone has installed it. Approved 2026-12-26.
            applicationId = "io.github.navarojreddy48.samvahi"
            signingConfig = signingConfigs.findByName("release")
        }
        // Firebase reads these at start. No Google build plugin is needed; without the file there are no notifications.
        configureEach {
            val firebase = file("src/$name/google-services.json")
            if (firebase.exists()) {
                val root = groovy.json.JsonSlurper().parse(firebase) as Map<*, *>
                val project = root["project_info"] as Map<*, *>
                val client = (root["client"] as List<*>).first() as Map<*, *>
                resValue("string", "google_app_id", (client["client_info"] as Map<*, *>)["mobilesdk_app_id"] as String)
                resValue("string", "google_api_key", ((client["api_key"] as List<*>).first() as Map<*, *>)["current_key"] as String)
                resValue("string", "gcm_defaultSenderId", project["project_number"] as String)
                resValue("string", "project_id", project["project_id"] as String)
            }
        }
    }
}

gradle.taskGraph.whenReady {
    val release = allTasks.any { it.project == project && Regex("(assemble|bundle|package)ProdRelease.*").matches(it.name) }
    if (release && android.signingConfigs.findByName("release") == null) {
        throw GradleException("No release key. Run tool/make_release_key.ps1 first.")
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    implementation("com.google.android.gms:play-services-code-scanner:16.1.0")
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
