# Application plugins

This page covers the plugins for the `:app` module. Use one of them in each application module.

| Plugin | Use for |
|--------|---------|
| `android-application-conventions` | App without Compose |
| `android-compose-application-conventions` | App with Compose |

Source files are in `convention/src/main/kotlin/`.

## android-application-conventions

Applies these plugins:

- `com.android.application`
- `com.google.devtools.ksp`
- `kotlin-parcelize`

Configures:

- `compileSdk`, `minSdk` and `targetSdk` from the catalog.
- Java source and target compatibility from the catalog. The Kotlin `jvmToolchain` uses `jdk`.
- `buildFeatures.buildConfig = true`.
- `testInstrumentationRunner = androidx.test.runner.AndroidJUnitRunner`.
- Packaging excludes for `META-INF/LICENSE.md`, `META-INF/LICENSE-notice.md` and `META-INF/*.kotlin_module`.

Build types:

| Build type | Settings |
|------------|----------|
| `debug` | `applicationIdSuffix = ".debug"`, minify off, debug signing, unit test coverage on (see below) |
| `release` | minify and resource shrinking on, release signing, ProGuard files, native debug symbols (`FULL`) |

For the release build, ProGuard uses `proguard-android-optimize.txt` and the module file `proguard-rules.pro`. Native debug symbols go into the AAB so Google Play can read native crashes.

## android-compose-application-conventions

Applies `android-application-conventions` and adds:

- `org.jetbrains.kotlin.plugin.compose`
- `org.jetbrains.kotlin.plugin.serialization`
- `buildFeatures.compose = true`
- Packaging excludes for `META-INF/AL2.0` and `META-INF/LGPL2.1`
- Dependencies `kotlinx-serialization-json` and `kotlinx-collections-immutable`

## Signing

The plugin reads signing files from the `config/` folder in the root of the host repo.

| Build type | File |
|------------|------|
| `debug` | `config/debug.keystore`. The alias is `androiddebugkey` and the password is `android`. |
| `release` | `config/signing_release.properties` |

The release file has four keys. Use your own values.

```properties
storeFile=config/release.keystore
storePassword=<store password>
keyAlias=<key alias>
keyPassword=<key password>
```

`storeFile` is a path relative to the root of the host repo. If the release file does not exist, the plugin prints a message and the release signing config stays empty.

Do not commit `config/signing_release.properties` or the release keystore. The debug keystore uses the public Android defaults, so you can commit it.

## Coverage property

Debug builds collect JaCoCo coverage by default. Pass `-Pcoverage=false` to turn it off. See [Project plugin](plugin-project.md#coverage).

## See also

- [Library plugins](plugins-library.md)
- [Project plugin](plugin-project.md)
- [Getting started](getting-started.md)

Back to the [README](../README.md).
