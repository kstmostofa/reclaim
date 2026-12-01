import Foundation

/// Download caches shared by every project on the Mac.
public enum PackageManagerCacheRules {
    public static func all(home: String) -> [any Rule] {
        let safe: [(String, String, String)] = [
            ("pm.npm", "npm cache", "/.npm/_cacache"),
            ("pm.pnpm", "pnpm store", "/Library/pnpm/store"),
            ("pm.yarn", "Yarn cache", "/Library/Caches/Yarn"),
            ("pm.pip", "pip cache", "/Library/Caches/pip"),
            ("pm.composer", "Composer cache", "/Library/Caches/composer"),
            ("pm.composerLegacy", "Composer cache", "/.composer/cache"),
            ("pm.gradleCaches", "Gradle caches", "/.gradle/caches"),
            ("pm.gradleWrapper", "Gradle wrapper downloads", "/.gradle/wrapper/dists"),
            ("pm.homebrew", "Homebrew downloads", "/Library/Caches/Homebrew"),
            ("pm.cocoapods", "CocoaPods cache", "/Library/Caches/CocoaPods"),
            ("pm.cargoRegistryCache", "Cargo download cache", "/.cargo/registry/cache"),
            ("pm.cargoRegistrySrc", "Cargo extracted sources", "/.cargo/registry/src"),
            ("pm.goBuild", "Go build cache", "/Library/Caches/go-build"),
            ("pm.npx", "npx packages", "/.npm/_npx"),
            ("pm.yarnBerry", "Yarn cache", "/.yarn/berry/cache"),
            ("pm.bun", "Bun cache", "/.bun/install/cache"),
            ("pm.deno", "Deno cache", "/Library/Caches/deno"),
            ("pm.uv", "uv cache", "/.cache/uv"),
            ("pm.poetry", "Poetry cache", "/Library/Caches/pypoetry"),
            ("pm.cargoGit", "Cargo git checkouts", "/.cargo/git"),
            ("pm.swiftPM", "Swift Package Manager cache", "/Library/Caches/org.swift.swiftpm"),
        ]
        var rules: [any Rule] = safe.map { id, title, suffix in
            LocationRule(
                id: id, title: title, path: home + suffix,
                category: .packageManagerCache, level: .safe,
                reason: "Packages kept so they need not be downloaded again.",
                consequence: "Downloaded again on demand the next time a project needs them."
            )
        }
        rules.append(LocationRule(
            id: "pm.pubCache", title: "Dart and Flutter packages", path: home + "/.pub-cache",
            category: .packageManagerCache, level: .rebuild,
            reason: "Every Dart and Flutter package version ever fetched, plus globally activated tools.",
            consequence: "Run flutter pub get in each project; global tools must be activated again."
        ))
        rules.append(LocationRule(
            id: "pm.playwright", title: "Playwright browsers", path: home + "/Library/Caches/ms-playwright",
            category: .packageManagerCache, level: .rebuild,
            reason: "Browser builds downloaded for Playwright tests.",
            consequence: "Run npx playwright install before running browser tests again."
        ))
        rules.append(LocationRule(
            id: "pm.goModules", title: "Go module cache", path: home + "/go/pkg/mod",
            category: .packageManagerCache, level: .rebuild,
            reason: "Every Go module version downloaded for your projects. Go keeps these files read-only.",
            consequence: "Downloaded again on the next go build; the same as go clean -modcache."
        ))
        rules.append(LocationRule(
            id: "pm.maven", title: "Maven repository", path: home + "/.m2/repository",
            category: .packageManagerCache, level: .rebuild,
            reason: "Every Maven artifact downloaded for Java and Kotlin projects, plus anything you installed with mvn install.",
            consequence: "Downloaded again on the next build; artifacts you built and installed yourself must be installed again."
        ))
        for root in ["/miniconda3", "/anaconda3", "/miniforge3", "/opt/anaconda3", "/opt/miniconda3", "/.conda"] {
            rules.append(LocationRule(
                id: "pm.conda", title: "Conda package cache", path: home + root + "/pkgs",
                category: .packageManagerCache, level: .rebuild,
                reason: "Package archives and extracted copies kept by conda. Environments keep their own files.",
                consequence: "Conda downloads packages again when you create or update an environment."
            ))
        }
        let browsers: [(String, String, String, String)] = [
            ("pm.puppeteer", "Puppeteer browsers", "/.cache/puppeteer", "Run npx puppeteer browsers install before running browser tests again."),
            ("pm.cypress", "Cypress app", "/Library/Caches/Cypress", "Run npx cypress install before running Cypress again."),
        ]
        for (id, title, suffix, consequence) in browsers {
            rules.append(LocationRule(
                id: id, title: title, path: home + suffix, category: .packageManagerCache, level: .rebuild,
                reason: "Browser builds downloaded for automated tests.", consequence: consequence
            ))
        }
        rules.append(LocationRule(
            id: "pm.huggingFace", title: "Hugging Face models", path: home + "/.cache/huggingface/hub",
            category: .packageManagerCache, level: .rebuild,
            reason: "Models and datasets downloaded by Hugging Face libraries.",
            consequence: "Each model downloads again the first time a script loads it, which can be many gigabytes."
        ))
        rules.append(LocationRule(
            id: "pm.ollama", title: "Ollama models", path: home + "/.ollama/models",
            category: .packageManagerCache, level: .rebuild,
            reason: "Local language models pulled with Ollama.",
            consequence: "Run ollama pull for each model you want to use again."
        ))
        return rules
    }
}
