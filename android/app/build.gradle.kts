import org.gradle.api.DefaultTask
import org.gradle.api.file.DirectoryProperty
import org.gradle.api.tasks.InputDirectory
import org.gradle.api.tasks.OutputDirectory
import org.gradle.api.tasks.TaskAction

plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    // END: FlutterFire Configuration
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

abstract class PrepareBrandingResources : DefaultTask() {
    @get:InputDirectory
    abstract val sourceDirectory: DirectoryProperty

    @get:OutputDirectory
    abstract val outputDirectory: DirectoryProperty

    @TaskAction
    fun copyArtwork() {
        val destination = outputDirectory.dir("drawable-nodpi").get().asFile
        destination.mkdirs()
        sourceDirectory.file("app_icon.png").get().asFile
            .copyTo(destination.resolve("whattodo_brand_light.png"), overwrite = true)
        sourceDirectory.file("app_icon_dark.png").get().asFile
            .copyTo(destination.resolve("whattodo_brand_dark.png"), overwrite = true)
    }
}

val prepareBrandingResources by tasks.registering(PrepareBrandingResources::class) {
    sourceDirectory.set(layout.projectDirectory.dir("../../assets/images"))
    outputDirectory.set(layout.buildDirectory.dir("generated/branding/res"))
}

androidComponents {
    onVariants { variant ->
        variant.sources.res?.addGeneratedSourceDirectory(
            prepareBrandingResources, PrepareBrandingResources::outputDirectory
        )
    }
}

android {
    namespace = "com.example.whattodo"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // Required by flutter_local_notifications
        isCoreLibraryDesugaringEnabled = true

        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.example.whattodo"

        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion

        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("debug")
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

// Required by flutter_local_notifications
dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
}
