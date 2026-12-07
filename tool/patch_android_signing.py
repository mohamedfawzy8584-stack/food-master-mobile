#!/usr/bin/env python3
"""Wire the repository signing key into the generated Android project.

`flutter create` generates android/ with a fresh debug keystore per CI run, so
every build would be signed with a different key and updates could not install
over the previous version. This script points the release build at the single
keystore stored in signing/ so every release keeps the same signature.
"""

import pathlib
import sys

app = pathlib.Path("android/app/build.gradle.kts")
if not app.exists():
    print("android/app/build.gradle.kts not found", file=sys.stderr)
    sys.exit(1)

src = app.read_text()
if 'signingConfigs.getByName("release")' in src:
    print("signing already patched")
    sys.exit(0)

imports = "import java.io.FileInputStream\nimport java.util.Properties\n\n"

props = """
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}
"""

signing = """    signingConfigs {
        create("release") {
            keyAlias = keystoreProperties["keyAlias"] as String
            keyPassword = keystoreProperties["keyPassword"] as String
            storeFile = file(keystoreProperties["storeFile"] as String)
            storePassword = keystoreProperties["storePassword"] as String
        }
    }

"""

src = imports + src

# The properties block has to sit after the plugins {} block, which Gradle
# requires to be the first statement of the script.
start = src.index("plugins {")
end = src.index("\n}", start) + 2
src = src[:end] + "\n" + props + src[end:]

src = src.replace("    buildTypes {", signing + "    buildTypes {", 1)
src = src.replace(
    'signingConfig = signingConfigs.getByName("debug")',
    'signingConfig = signingConfigs.getByName("release")',
)

app.write_text(src)
print("patched release signing")
