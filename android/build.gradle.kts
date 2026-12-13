allprojects {
    repositories {
        maven {
            // Google's mirror of Maven Central. repo.maven.apache.org answered
            // 429 to this runner more than once and cost emulator walks, so
            // Central is asked here first and the plain URL after.
            url = uri("https://maven-central.storage-download.googleapis.com/maven2/")
        }
        maven {
            // Flutter's own engine artifacts (io.flutter:x86_64_debug and
            // friends) live here. Without this line Gradle falls through to
            // Maven Central for them and a 429 stops the emulator build.
            url = uri("https://storage.googleapis.com/download.flutter.io")
        }
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
