plugins {
    id("maven-publish")
    id("com.android.library")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
}
group = "design.boopify"
version = "0.2.0"

android {
    namespace = "dev.boopify.compose"
    compileSdk = 35
    defaultConfig {
        minSdk = 24
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
    }
    buildFeatures { compose = true }
    publishing {
        singleVariant("release") { withSourcesJar() }
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}
publishing {
    repositories {
        maven {
            name = "boopify"
            url = layout.buildDirectory.dir("repository").get().asFile.toURI()
        }
    }
    publications {
        register<MavenPublication>("release") {
            artifactId = "compose"
            afterEvaluate { from(components["release"]) }
            pom {
                name.set("Boopify for Jetpack Compose")
                description.set("Animated vector icons for Android with 100 bundled icons in nine styles.")
                url.set("https://boopify.design/docs/kotlin")
                licenses {
                    license {
                        name.set("Boopify License")
                        url.set("https://boopify.design/terms")
                        distribution.set("repo")
                    }
                }
                scm {
                    connection.set("scm:git:https://github.com/DEIO-INC/boopify-sdk.git")
                    url.set("https://github.com/DEIO-INC/boopify-sdk")
                }
            }
        }
    }
}
kotlin { jvmToolchain(17) }
dependencies {
    api("androidx.compose.ui:ui:1.7.8")
    implementation("androidx.compose.foundation:foundation:1.7.8")
    implementation("androidx.compose.animation:animation-core:1.7.8")
    implementation("androidx.compose.runtime:runtime:1.7.8")
    testImplementation("junit:junit:4.13.2")
    androidTestImplementation("androidx.test.ext:junit:1.2.1")
    androidTestImplementation("androidx.test:runner:1.6.2")
}
