# Library plugins

This page covers the plugins for library and feature modules. Use them for every module that is not the app.

| Plugin | Use for |
|--------|---------|
| `android-library-conventions` | Library module without Compose |
| `android-feature-conventions` | Feature module without Compose |
| `android-compose-library-conventions` | Library module with Compose |
| `android-compose-feature-conventions` | Feature module with Compose |

## How they relate

```
android-library-conventions
├── android-feature-conventions
└── android-compose-library-conventions
    └── android-compose-feature-conventions
```

The feature plugins add nothing. They only apply their parent. Use them so the build file shows the module type.

## android-library-conventions

Applies:

- `com.android.library`
- `com.google.devtools.ksp`
- `kotlin-parcelize`

Configures:

- `compileSdk` and `minSdk` from the catalog.
- `testOptions.targetSdk` from the catalog. This is used by instrumented tests.
- Java source and target compatibility from the catalog. The Kotlin `jvmToolchain` uses `jdk`.
- Debug build type: minify off, unit test coverage on (see [Project plugin](plugin-project.md#coverage)).
- Packaging excludes for `META-INF/LICENSE.md` and `META-INF/LICENSE-notice.md`.
- Unit-test JVMs start with the Byte Buddy agent (`-javaagent`), so MockK never has to attach it at run time. The attach can fail on macOS after some Robolectric tests, and every MockK test after that fails with `Could not self-attach to current VM`. See `UnitTestExtension.kt`.

## android-feature-conventions

Applies `android-library-conventions` only.

## android-compose-library-conventions

Applies `android-library-conventions` and adds:

- `org.jetbrains.kotlin.plugin.compose`
- `buildFeatures.compose = true`
- Packaging excludes for `META-INF/AL2.0` and `META-INF/LGPL2.1`
- Dependency `kotlinx-collections-immutable`

## android-compose-feature-conventions

Applies `android-compose-library-conventions` only.

## Example

```kotlin
// core/network/build.gradle.kts
plugins {
    alias(libs.plugins.android.library.conventions)
}

android {
    namespace = "com.example.app.core.network"
}
```

## Screenshot tests

To add screenshot tests to a library module, also apply [`android-screenshot-test-conventions`](screenshot-tests.md).

## See also

- [Application plugins](plugins-application.md)
- [Screenshot tests](screenshot-tests.md)
- [Dependency helpers](dependency-helpers.md)

Back to the [README](../README.md).
