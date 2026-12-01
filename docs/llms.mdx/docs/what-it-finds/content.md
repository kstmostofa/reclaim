# What it finds (/docs/what-it-finds)

Every suggestion comes from one of these rules. A rule looks only at a folder's name, where it is and the files beside it; once a folder matches, nothing inside it is listed again. `~` means your home folder.

## Build caches [#build-caches]

Output your project's tooling recreates on the next build or dev-server start. That first build is slower.

| What | Matched when | Level |
| --- | --- | --- |
| Next.js build cache | `.next` beside a `package.json` | <Level of="safe" /> |
| Nuxt build cache | `.nuxt` beside a `package.json` | <Level of="safe" /> |
| SvelteKit build cache | `.svelte-kit` beside a `package.json` | <Level of="safe" /> |
| Turborepo cache | any `.turbo` folder | <Level of="safe" /> |
| Parcel cache | any `.parcel-cache` folder | <Level of="safe" /> |
| Dart tool cache | `.dart_tool` beside a `pubspec.yaml` | <Level of="safe" /> |
| Python bytecode cache | any `__pycache__` folder | <Level of="safe" /> |
| Rust build output | `target` beside a `Cargo.toml` | <Level of="safe" /> |
| Gradle project cache | `.gradle` beside a Gradle build or settings file | <Level of="safe" /> |
| Swift package build output | `.build` beside a `Package.swift` | <Level of="safe" /> |
| Maven build output | `target` beside a `pom.xml` | <Level of="safe" /> |
| Angular build cache | `.angular` beside an `angular.json` | <Level of="safe" /> |
| Android build intermediates | `build/intermediates`; built APKs in `build/outputs` are kept | <Level of="safe" /> |
| Xcode DerivedData | each project folder in `~/Library/Developer/Xcode/DerivedData` | <Level of="safe" /> |
| Unreal Engine build cache | `Intermediate` and `DerivedDataCache` beside a `.uproject` file; shaders compile again once | <Level of="safe" /> |
| Unreal Engine binaries | `Binaries` beside a `.uproject` file; build the project again | <Level of="rebuild" /> |
| Unity project library | `Library` beside a `ProjectSettings` folder; Unity reimports every asset, which can take a long time | <Level of="rebuild" /> |

## Dependencies [#dependencies]

Packages your project installed. Run the install command again before using the project.

| What | Matched when | To get it back | Level |
| --- | --- | --- | --- |
| Node packages | `node_modules` beside a `package.json` | `npm install`, `pnpm install` or `yarn` | <Level of="rebuild" /> |
| Composer packages | `vendor` beside a `composer.json` | `composer install` | <Level of="rebuild" /> |
| CocoaPods | `Pods` beside a `Podfile` | `pod install` | <Level of="rebuild" /> |
| Python virtual environment | `venv`, `.venv` or `env` containing `pyvenv.cfg` | `python -m venv`, then reinstall requirements | <Level of="rebuild" /> |
| Terraform providers and modules | `.terraform` beside a `.terraform.lock.hcl` | `terraform init` | <Level of="rebuild" /> |

<Callout>
Packages that tools installed for themselves are skipped: anything in a hidden folder in your home (such as `~/.vscode/extensions` or `~/.composer`), in `~/Library`, or in system and Homebrew locations. Deleting those would break the tool, and there is no project to reinstall into.
</Callout>

## Package caches [#package-caches]

Downloads shared by every project, kept so they need not be fetched again. Deleting them only costs a re-download the next time a project needs them.

| What | Location | Level |
| --- | --- | --- |
| npm cache | `~/.npm/_cacache` | <Level of="safe" /> |
| pnpm store | `~/Library/pnpm/store` | <Level of="safe" /> |
| Yarn cache | `~/Library/Caches/Yarn` | <Level of="safe" /> |
| pip cache | `~/Library/Caches/pip` | <Level of="safe" /> |
| Composer cache | `~/Library/Caches/composer`, `~/.composer/cache` | <Level of="safe" /> |
| Gradle caches and wrapper downloads | `~/.gradle/caches`, `~/.gradle/wrapper/dists` | <Level of="safe" /> |
| Homebrew downloads | `~/Library/Caches/Homebrew` | <Level of="safe" /> |
| CocoaPods cache | `~/Library/Caches/CocoaPods` | <Level of="safe" /> |
| Cargo downloads and sources | `~/.cargo/registry/cache`, `~/.cargo/registry/src` | <Level of="safe" /> |
| Go build cache | `~/Library/Caches/go-build` | <Level of="safe" /> |
| npx packages | `~/.npm/_npx` | <Level of="safe" /> |
| Yarn cache (Berry) | `~/.yarn/berry/cache` | <Level of="safe" /> |
| Bun cache | `~/.bun/install/cache` | <Level of="safe" /> |
| Deno cache | `~/Library/Caches/deno` | <Level of="safe" /> |
| uv cache | `~/.cache/uv` | <Level of="safe" /> |
| Poetry cache | `~/Library/Caches/pypoetry` | <Level of="safe" /> |
| Cargo git checkouts | `~/.cargo/git` | <Level of="safe" /> |
| Swift Package Manager cache | `~/Library/Caches/org.swift.swiftpm` | <Level of="safe" /> |
| Dart and Flutter packages | `~/.pub-cache`; run `flutter pub get` afterwards | <Level of="rebuild" /> |
| Playwright browsers | `~/Library/Caches/ms-playwright`; run `npx playwright install` afterwards | <Level of="rebuild" /> |
| Puppeteer browsers | `~/.cache/puppeteer`; run `npx puppeteer browsers install` afterwards | <Level of="rebuild" /> |
| Cypress app | `~/Library/Caches/Cypress`; run `npx cypress install` afterwards | <Level of="rebuild" /> |
| Go module cache | `~/go/pkg/mod`; Go makes these files read-only, and Reclaim makes them writable to delete them, like `go clean -modcache` | <Level of="rebuild" /> |
| Maven repository | `~/.m2/repository`; artifacts you installed yourself with `mvn install` must be installed again | <Level of="rebuild" /> |
| Conda package cache | `pkgs` in `~/miniconda3`, `~/anaconda3`, `~/miniforge3`, `~/opt/…` or `~/.conda`; environments keep their files | <Level of="rebuild" /> |
| Hugging Face models | `~/.cache/huggingface/hub`; each model downloads again when a script loads it | <Level of="rebuild" /> |
| Ollama models | `~/.ollama/models`; run `ollama pull` for each model again | <Level of="rebuild" /> |

## App caches and logs [#app-caches-and-logs]

| What | Location | Level |
| --- | --- | --- |
| App cache | each folder in `~/Library/Caches`. The app rebuilds it and may start slower once. | <Level of="safe" /> |
| Logs | each item in `~/Library/Logs`, including crash reports | <Level of="safe" /> |
| Editor caches | `Cache`, `CachedData`, `CachedExtensionVSIXs`, `Code Cache` and `GPUCache` in VS Code, Cursor, Windsurf and VSCodium's Application Support folder. Settings and extensions are kept. | <Level of="safe" /> |
| Gradle daemon logs | `~/.gradle/daemon` | <Level of="safe" /> |

If the app a cache belongs to is running, the item shows a warning. Quit the app first.

## Mobile tooling [#mobile-tooling]

| What | Matched when | After deleting | Level |
| --- | --- | --- | --- |
| Android emulator snapshots | `snapshots` inside an emulator folder | The emulator cold-boots once | <Level of="safe" /> |
| Android emulator user data | `userdata-qemu.img` in an emulator folder | The emulator starts as if factory reset | <Level of="personal" /> |
| iOS device support | each version in `~/Library/Developer/Xcode/iOS DeviceSupport` | Copied again when that device is connected | <Level of="rebuild" /> |
| watchOS, tvOS and visionOS device support | each version in the matching `DeviceSupport` folder | Copied again when that device is connected | <Level of="rebuild" /> |
| Android system images | each version in `~/Library/Android/sdk/system-images` | Emulators using it won't start until you download it again in the SDK Manager | <Level of="rebuild" /> |
| Android tools cache | `~/.android/cache` | Downloaded again when needed | <Level of="safe" /> |
| Flutter SDK versions | each version in `~/fvm/versions` | Run `fvm install` in projects that use it | <Level of="rebuild" /> |
| Simulator runtimes and unavailable simulators | listed under [Simulators](/docs/docker#simulators), removed with `xcrun simctl` | See there | — |
| Xcode archives | each archive in `~/Library/Developer/Xcode/Archives` | That build can't be exported, resubmitted or used to symbolicate crash reports | <Level of="personal" /> |
| Simulator caches | `~/Library/Developer/CoreSimulator/Caches` | Recreated when needed | <Level of="safe" /> |

## App leftovers [#app-leftovers]

Folders in `~/Library/Containers` and `~/Library/Application Support` named after an app's identifier (such as `com.docker.docker`) when no installed app has that identifier. Apple's own folders are never included, and an extension's folder counts as its app's. <Level of="personal" />

## Trash and old downloads [#trash-and-old-downloads]

| What | Matched when | Level |
| --- | --- | --- |
| In the Trash | each item in your Trash; deleting it is the same as emptying the Trash | <Level of="safe" /> |
| Old download | each item in `~/Downloads` not changed for 90 days (adjustable) | <Level of="personal" /> |

## Large files [#large-files]

Files of 500 MB or more (adjustable) that no rule above covers, outside apps and photo libraries. <Level of="personal" />

## Docker [#docker]

From Docker's own disk-usage report, when an engine is running. See [Docker and OrbStack](/docs/docker).

## System junk [#system-junk]

Most of these belong to root, so deleting them needs the [helper](/docs/system). Items macOS protects are skipped even then.

| What | Location | Level |
| --- | --- | --- |
| System cache | each folder in `/Library/Caches` | <Level of="safe" /> |
| System logs | each item in `/Library/Logs` and `/private/var/log` | <Level of="safe" /> |

## Never suggested or deleted [#never-suggested-or-deleted]

- Anything inside an app, framework, photo or music library, or other bundle.
- Folders you list under [Never scan these folders](/docs/settings#scanning).
- Your Music, TV and Photos libraries, which macOS protects with permissions of their own.
- Protected folders, which cannot be deleted as a whole from anywhere in the app. See the [FAQ](/docs/faq#protected-folders).