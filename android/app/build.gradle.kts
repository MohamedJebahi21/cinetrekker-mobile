import java.io.FileInputStream
import java.security.KeyStore
import java.util.Properties
import com.android.build.api.dsl.ApplicationExtension
import org.jetbrains.kotlin.gradle.dsl.JvmTarget
import org.jetbrains.kotlin.gradle.dsl.KotlinVersion

var releaseSigningConfigValid = false

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services")
}

extensions.configure<ApplicationExtension> {
    namespace = "com.cinetrekker.android"
    compileSdk = 36
    ndkVersion = "28.2.13676358"

    defaultConfig {
        applicationId = "com.cinetrekker.android"
        minSdk = 24
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    val keystorePropertiesFile = rootProject.file("key.properties")
    val keystoreProperties = Properties()
    var releaseStoreFile: java.io.File? = null

    if (keystorePropertiesFile.exists()) {
        try {
            FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
            val storeFilePath = keystoreProperties.getProperty("storeFile")
            val storePassword = keystoreProperties.getProperty("storePassword")
            val keyAlias = keystoreProperties.getProperty("keyAlias")
            val keyPassword = keystoreProperties.getProperty("keyPassword")

            if (!storeFilePath.isNullOrBlank() &&
                !storePassword.isNullOrBlank() &&
                !keyAlias.isNullOrBlank() &&
                !keyPassword.isNullOrBlank()
            ) {
                val candidateFile = if (rootProject.file(storeFilePath).exists()) {
                    rootProject.file(storeFilePath)
                } else {
                    project.file(storeFilePath)
                }

                if (candidateFile.exists() && candidateFile.length() > 0L) {
                    var loaded = false
                    try {
                        val ks = KeyStore.getInstance(KeyStore.getDefaultType())
                        FileInputStream(candidateFile).use { fis ->
                            ks.load(fis, storePassword.toCharArray())
                        }
                        if (ks.isKeyEntry(keyAlias) &&
                            ks.getKey(keyAlias, keyPassword.toCharArray()) != null
                        ) {
                            loaded = true
                        }
                    } catch (_: Exception) {
                        try {
                            val ks = KeyStore.getInstance("JKS")
                            FileInputStream(candidateFile).use { fis ->
                                ks.load(fis, storePassword.toCharArray())
                            }
                            if (ks.isKeyEntry(keyAlias) &&
                                ks.getKey(keyAlias, keyPassword.toCharArray()) != null
                            ) {
                                loaded = true
                            }
                        } catch (_: Exception) {
                            loaded = false
                        }
                    }

                    if (loaded) {
                        releaseSigningConfigValid = true
                        releaseStoreFile = candidateFile
                    }
                }
            }
        } catch (_: Exception) {
            releaseSigningConfigValid = false
        }
    }

    signingConfigs {
        create("release") {
            if (releaseSigningConfigValid && releaseStoreFile != null) {
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                storeFile = releaseStoreFile
                storePassword = keystoreProperties.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        getByName("debug") {
            isMinifyEnabled = false
        }
        getByName("release") {
            signingConfig = if (releaseSigningConfigValid) {
                signingConfigs.getByName("release")
            } else {
                null
            }
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    packaging {
        resources {
            excludes += setOf("META-INF/AL2.0", "META-INF/LGPL2.1")
        }
    }
}

val validateCineTrekkerReleaseSigning = tasks.register("validateCineTrekkerReleaseSigning") {
    doLast {
        if (!releaseSigningConfigValid) {
            throw GradleException(
                "Release builds require a valid local android/key.properties and release keystore. " +
                    "Debug signing is not used as a release fallback.",
            )
        }
    }
}

tasks.configureEach {
    val isReleasePackagingTask =
        name.contains("Release", ignoreCase = true) &&
            (name.startsWith("assemble", ignoreCase = true) ||
                name.startsWith("bundle", ignoreCase = true) ||
                name.startsWith("package", ignoreCase = true))
    if (isReleasePackagingTask) {
        dependsOn(validateCineTrekkerReleaseSigning)
    }
}

val releasePackagingRequested = gradle.startParameter.taskNames.any { requested ->
    val taskName = requested.substringAfterLast(':')
    taskName.contains("Release", ignoreCase = true) &&
        (taskName.startsWith("assemble", ignoreCase = true) ||
            taskName.startsWith("bundle", ignoreCase = true) ||
            taskName.startsWith("package", ignoreCase = true))
}
if (releasePackagingRequested && !releaseSigningConfigValid) {
    throw GradleException(
        "Release builds require a valid local android/key.properties and release keystore. " +
            "Debug signing is not used as a release fallback.",
    )
}

kotlin {
    compilerOptions {
        jvmTarget.set(JvmTarget.JVM_17)
        languageVersion.set(KotlinVersion.KOTLIN_2_0)
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
