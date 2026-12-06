import ProjectDescription

let settings = Environment.selfCompiled.getBoolean(default: false)

let version: String = "2.2.0"
let build: String = "159_CUSTOM_PINNING"

func corkTarget(configureWithSelfCompiled: Bool) -> ProjectDescription.Target {
    var additionalCompilationConditions = [String]()
    if configureWithSelfCompiled {
        additionalCompilationConditions.append ("SELF_COMPILED")
    }
    
    let targetName = configureWithSelfCompiled ? "Self-Compiled" : "Cork"
    
    return Target.target(
        name: targetName,
        destinations: [.mac],
        product: .app,
        productName: "Cork",
        bundleId: "eu.davidbures.cork",
        deploymentTargets: .macOS("14.0.0"),
        infoPlist: .file(path: "Cork/Info.plist"),
        sources: [
            "Cork/**/*.swift",
        ], resources: [
            "Cork/**/*.xcassets",
            "Cork/**/*.xcstrings",
            "PrivacyInfo.xcprivacy",
            "Cork/Logic/Helpers/Programs/Sudo Helper",
            "Cork/AppIcon.icon"
        ], dependencies: [
            // .target(name: "CorkHelp"),
            .target(corkSharedTarget),
            .target(corkNotificationsTarget),
            .target(corkModelsTarget),
            .target(corkTerminalFunctionsTarget),
            .target(corkIntentsTarget),
            .target(corkFeature_brewfiles),
            .target(corkFeature_xattrHandling),
            .external(name: "LaunchAtLogin"),
            .external(name: "DavidFoundation"),
            .external(name: "ApplicationInspector"),
            .external(name: "ButtonKit"),
            .external(name: "FactoryKit"),
            .external(name: "Defaults"),
            .external(name: "DefaultsMacros"),
            .external(name: "Subprocess"),
            .package(product: "SwiftLintBuildToolPlugin", type: .plugin)
        ], settings: .settings(configurations: [
            .debug(
                name: "Debug",
                settings: [:].swiftActiveCompilationConditions(["DEBUG"] + additionalCompilationConditions),
                xcconfig: .relativeToRoot("xcconfigs/Cork.xcconfig")
            ),
            .release(
                name: "Release",
                settings: [:].swiftActiveCompilationConditions(additionalCompilationConditions),
                xcconfig: .relativeToRoot("xcconfigs/Cork.xcconfig")
            ),
        ])
    )
}

let corkSharedTarget: ProjectDescription.Target = .target(
    name: "CorkShared",
    destinations: [.mac],
    product: .staticLibrary,
    bundleId: "eu.davidbures.cork-shared",
    deploymentTargets: .macOS("14.0.0"),
    sources: [
        "Modules/Shared/**/*.swift"
    ],
    resources: [
        "Cork/**/*.xcassets",
        "Cork/**/*.xcstrings",
        "PrivacyInfo.xcprivacy",
        "Cork/Logic/Helpers/Programs/Sudo Helper",
    ],
    dependencies: [
        .external(name: "Defaults"),
        .external(name: "FactoryKit"),
        .external(name: "BetterProgress"),
        .external(name: "ZIPFoundation"),
        .external(name: "DavidFoundation")
    ],
    settings: .settings(configurations: [
        .debug(
            name: "Debug",
            xcconfig: .relativeToRoot("xcconfigs/Cork.xcconfig")
        ),
        .release(
            name: "Release",
            xcconfig: .relativeToRoot("xcconfigs/Cork.xcconfig")
        )
    ])
)

let corkNotificationsTarget: ProjectDescription.Target = .target(
    name: "CorkNotifications",
    destinations: [.mac],
    product: .staticLibrary,
    bundleId: "eu.davidbures.cork-notifications",
    deploymentTargets: .macOS("14.0.0"),
    sources: [
        "Modules/Notifications/**/*.swift"
    ],
    dependencies: [
        .target(corkSharedTarget)
    ],
    settings: .settings(configurations: [
        .debug(
            name: "Debug",
            xcconfig: .relativeToRoot("xcconfigs/Cork.xcconfig")
        ),
        .release(
            name: "Release",
            xcconfig: .relativeToRoot("xcconfigs/Cork.xcconfig")
        )
    ])
)

let corkTerminalFunctionsTarget: ProjectDescription.Target = .target(
    name: "CorkTerminalFunctions",
    destinations: [.mac],
    product: .staticLibrary,
    bundleId: "eu.davidbures.cork-terminal-functions",
    deploymentTargets: .macOS("14.0.0"),
    sources: [
        .glob("Modules/TerminalSupport/**/*.swift", excluding: ["Modules/TerminalSupport/Tests/**"])
    ],
    resources: [
        "Modules/TerminalSupport/**/*.xcstrings"
    ],
    dependencies: [
        .target(corkSharedTarget),
        .external(name: "Subprocess"),
        .external(name: "FactoryKit")
    ],
    settings: .settings(configurations: [
        .debug(
            name: "Debug",
            xcconfig: .relativeToRoot("xcconfigs/Cork.xcconfig")
        ),
        .release(
            name: "Release",
            xcconfig: .relativeToRoot("xcconfigs/Cork.xcconfig")
        )
    ])
)
let corkTerminalFunctionsTestsTarget: ProjectDescription.Target = .target(
    name: "CorkTerminalFunctionsTests",
    destinations: [.mac],
    product: .unitTests,
    bundleId: "eu.davidbures.cork-terminal-functions-tests",
    deploymentTargets: .macOS("14.0.0"),
    sources: [
        "Modules/TerminalSupport/Tests/**/*.swift"
    ],
    dependencies: [
        .target(corkTerminalFunctionsTarget)
    ],
)


let corkModelsTarget: ProjectDescription.Target = .target(
    name: "CorkModels",
    destinations: [.mac],
    product: .staticLibrary,
    bundleId: "eu.davidbures.cork-models",
    deploymentTargets: .macOS("14.0.0"),
    sources: [
        "Modules/Packages/PackagesModels/**/*.swift"
    ],
    resources: [
        "Cork/**/*.xcassets",
        "Cork/**/*.xcstrings",
        "PrivacyInfo.xcprivacy",
        "Cork/Logic/Helpers/Programs/Sudo Helper",
    ],
    dependencies: [
        .target(corkSharedTarget),
        .target(corkNotificationsTarget),
        .target(corkTerminalFunctionsTarget),
        .external(name: "ApplicationInspector"),
        .external(name: "FactoryKit"),
        .external(name: "Defaults"),
        .external(name: "DefaultsMacros"),
        .external(name: "Subprocess"),
        .external(name: "ButtonKit")
    ],
    settings: .settings(configurations: [
        .debug(
            name: "Debug",
            xcconfig: .relativeToRoot("xcconfigs/Cork.xcconfig")
        ),
        .release(
            name: "Release",
            xcconfig: .relativeToRoot("xcconfigs/Cork.xcconfig")
        )
    ])
)

let corkIntentsTarget: ProjectDescription.Target = .target(
    name: "CorkIntents",
    destinations: [.mac],
    product: .staticLibrary,
    bundleId: "eu.davidbures.cork-intents",
    deploymentTargets: .macOS("14.0.0"),
    sources: [
        "Modules/Intents/**/*.swift"
    ],
    dependencies: [
        .target(corkSharedTarget),
        .external(name: "FactoryKit")
    ],
    settings: .settings(configurations: [
        .debug(
            name: "Debug",
            xcconfig: .relativeToRoot("xcconfigs/Cork.xcconfig")
        ),
        .release(
            name: "Release",
            xcconfig: .relativeToRoot("xcconfigs/Cork.xcconfig")
        )
    ])
)

let corkFeature_xattrHandling: ProjectDescription.Target = .target(
    name: "CorkFeature_XattrHandling",
    destinations: [.mac],
    product: .staticLibrary,
    bundleId: "eu.davidbures.cork-feature.xattr-handling",
    deploymentTargets: .macOS("14.0.0"),
    sources: [
        "Modules/Features/XATTR Handling/**/*.swift"
    ],
    resources: [
        "Cork/**/*.xcassets",
        "Cork/**/*.xcstrings",
        "PrivacyInfo.xcprivacy",
    ],
    dependencies: [
        .target(corkSharedTarget),
        .external(name: "FactoryKit"),
        .external(name: "Defaults"),
        .external(name: "DefaultsMacros"),
        .external(name: "XAttr")
    ],
    settings: .settings(configurations: [
        .debug(
            name: "Debug",
            xcconfig: .relativeToRoot("xcconfigs/Cork.xcconfig")
        ),
        .release(
            name: "Release",
            xcconfig: .relativeToRoot("xcconfigs/Cork.xcconfig")
        )
    ])
)

let corkFeature_brewfiles: ProjectDescription.Target = .target(
    name: "CorkFeature_Brewfiles",
    destinations: [.mac],
    product: .staticLibrary,
    bundleId: "eu.davidbures.cork-feature.brewfiles",
    deploymentTargets: .macOS("14.0.0"),
    sources: [
        "Modules/Features/Brewfiles/**/*.swift"
    ],
    dependencies: [
        .target(corkSharedTarget),
        .target(corkModelsTarget),
        .external(name: "FactoryKit"),
        .external(name: "Defaults"),
        .external(name: "DefaultsMacros"),
    ],
    settings: .settings(configurations: [
        .debug(
            name: "Debug",
            xcconfig: .relativeToRoot("xcconfigs/Cork.xcconfig")
        ),
        .release(
            name: "Release",
            xcconfig: .relativeToRoot("xcconfigs/Cork.xcconfig")
        )
    ])
)

let corkHelpTarget: ProjectDescription.Target = .target(
    name: "CorkHelp",
    destinations: [.mac],
    product: .bundle,
    bundleId: "eu.davidbures.corkhelp",
    deploymentTargets: .macOS("14.0.0"),
    settings: .settings(configurations: [
        .debug(
            name: "Debug",
            xcconfig: .relativeToRoot("xcconfigs/CorkHelp.xcconfig")
        ),
        .release(
            name: "Release",
            xcconfig: .relativeToRoot("xcconfigs/CorkHelp.xcconfig")
        ),
    ])
)

let corkTestsTarget: ProjectDescription.Target = .target(
    name: "CorkTests",
    destinations: [.mac],
    product: .unitTests,
    bundleId: "eu.davidbures.cork-tests",
    deploymentTargets: .macOS("14.0.0"),
    sources: [
        "Tests/**",
        "Cork/**/*.swift"
    ],
    dependencies: [
        .target(name: "Cork")
    ]
)

let project = Project(
    name: "Cork",
    options: .options(
        automaticSchemesOptions: .enabled(runLanguage: "en"), 
        developmentRegion: "en"
    ),
    packages: [
        .remote(url: "https://github.com/SimplyDanny/SwiftLintPlugins", requirement: .upToNextMajor(from: "0.56.2")),
    ],
    settings: .settings(
        base: [
            "SWIFT_VERSION": "6.0",
            "MARKETING_VERSION": .init(stringLiteral: version),
            "CURRENT_PROJECT_VERSION": .init(stringLiteral: build)
        ],
        configurations: [
            .debug(
                name: "Debug",
//                settings: [:].swiftActiveCompilationConditions(["DEBUG"]),
                xcconfig: .relativeToRoot("xcconfigs/Project.xcconfig")
            ),
            .release(
                name: "Release",
                xcconfig: .relativeToRoot("xcconfigs/Project.xcconfig")
            ),
        ]),
    targets: [
        corkTarget(configureWithSelfCompiled: false),
        corkTarget(configureWithSelfCompiled: true),
        corkSharedTarget,
        corkTerminalFunctionsTarget,
        corkModelsTarget,
        corkIntentsTarget,
        corkNotificationsTarget,
        corkHelpTarget,
        corkFeature_brewfiles,
        corkFeature_xattrHandling,
        corkTestsTarget,
        corkTerminalFunctionsTestsTarget
    ]

)
