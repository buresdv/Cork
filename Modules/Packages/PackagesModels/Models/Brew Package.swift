//
//  Brew Package.swift
//  Cork
//
//  Created by David Bureš - P on 28.10.2025.
//

import AppIntents
import AppKit
import Charts
import CorkShared
import CorkTerminalFunctions
import DavidFoundation
import FactoryKit
import Foundation
import SwiftData
import SwiftUI

/// A representation of the loaded ``BrewPackage``s
/// Includes packages that were loaded properly, along those whose loading failed
public typealias BrewPackages = Set<Result<BrewPackage, BrewPackage.PackageLoadingError>>

/// A representation of a Homebrew package
public struct BrewPackage: Identifiable, Equatable, Hashable, Codable, Sendable, Modifiable, Package
{
    public init(
        rawName: String,
        type: BrewPackage.PackageType,
        isTagged: Bool? = nil,
        isPinned: Bool? = nil,
        installedOn: Date?,
        versions: [String],
        url: URL?,
        executableURL: URL?,
        installedIntentionally: Bool? = nil,
        sizeInBytes: Int64?,
        downloadCount: Int?
    )
    {
        self.id = .init()
        self.internalName = .init(from: rawName)
        self.type = type
        self.isTagged = isTagged ?? false
        self.isPinned = isPinned ?? false
        self.installedOn = installedOn
        self.versions = versions
        self.url = url
        self.executableURL = executableURL
        self.installedIntentionally = self.type == .cask ? true : installedIntentionally ?? false // If the package is cask, it was installed intentionally. If it's a formula, check if an override was provided, and if not, set it to false
        self.sizeInBytes = sizeInBytes
        self.downloadCount = downloadCount
        self.isBeingModified = false
    }

    public init(
        minimalPackageFromName: String,
        type: BrewPackage.PackageType
    )
    {
        self.id = .init()

        self.internalName = .init(from: minimalPackageFromName)
        self.type = type

        self.isTagged = false
        self.isPinned = false
        self.installedOn = nil
        self.versions = .init()
        self.url = .init(string: "")
        self.executableURL = nil
        self.installedIntentionally = false
        self.sizeInBytes = 0
        self.downloadCount = 0
        self.isBeingModified = false
    }

    public var id: UUID
    public var internalName: BrewPackageName

    public var type: PackageType

    public var displayableType: BrewPackage.PackageType? { type }

    public var isTagged: Bool = false

    public var isPinned: Bool

    public var installedOn: Date?
    public let versions: [String]

    /// URL to the package in the Homebrew folder
    public let url: URL?
    
    /// URL for a Cask's executable, if it has one
    public let executableURL: URL?

    public var installedIntentionally: Bool

    public let sizeInBytes: Int64?

    /// Download count for top packages
    public let downloadCount: Int?

    public var isBeingModified: Bool = false

    public func getFormattedVersions() -> String
    {
        return versions.formatted(.list(type: .and))
    }

    public enum PackageType: String, CustomStringConvertible, Plottable, AppEntity, Codable
    {
        case formula
        case cask

        /// User-readable description of the package type
        public var description: String
        {
            switch self
            {
            case .formula:
                return String(localized: "package-details.type.formula")
            case .cask:
                return String(localized: "package-details.type.cask")
            }
        }

        /// Localization keys for description of the package type
        public var localizableDescription: LocalizedStringKey
        {
            switch self
            {
            case .formula:
                return "package-details.type.formula"
            case .cask:
                return "package-details.type.cask"
            }
        }

        /// Icon for the package type
        public var icon: Image
        {
            switch self
            {
            case .formula:
                return .init(systemName: "apple.terminal")
            case .cask:
                return .init(systemName: "cursor.rays")
            }
        }

        /// Icon for when something goes wrong with the type
        public var iconForFailures: Image
        {
            switch self
            {
            case .formula:
                return .init("custom.terminal.badge.xmark")
            case .cask:
                return .init("custom.cursor.rays.badge.xmark")
            }
        }

        /// Parent folder for this package type
        public var parentFolder: URL
        {
            switch self
            {
            case .formula:
                return AppConstants.shared.brewCellarPath
            case .cask:
                return AppConstants.shared.brewCaskPath
            }
        }

        /// Folder where this package is SUPPOSED to be pinned to
        ///
        /// For accessing the actual folder, use the var on ``AppConstants``
        public var expectedPinsPath: URL
        {
            switch self
            {
            case .formula:
                return AppConstants.shared.homebrewVariablesPath.appending(component: "pinned")
            case .cask:
                return AppConstants.shared.homebrewVariablesPath.appending(component: "pinned_casks")
            }
        }

        /// Accessibility representation
        public var accessibilityLabel: LocalizedStringKey
        {
            switch self
            {
            case .formula:
                return "accessibility.label.package-type.formula"
            case .cask:
                return "accessibility.label.package-type.cask"
            }
        }

        public static let typeDisplayRepresentation: TypeDisplayRepresentation = .init(name: "package-details.type")

        public var displayRepresentation: DisplayRepresentation
        {
            switch self
            {
            case .formula:
                DisplayRepresentation(title: "package-details.type.formula")
            case .cask:
                DisplayRepresentation(title: "package-details.type.cask")
            }
        }
    }

    // MARK: - Logic

    /// How precise the retrieved name should be - if it's about the package in general, or the very specific version of that package
    public enum NameRetrievalPrecision
    {
        /// Includes only the base name
        case general

        /// Includes the base name and the bound version, if one exists
        case precise

        /// Includes the bound version, mimicking the name view
        case inlineFormatted
    }

    public enum NameDisplayComponents: Equatable, Sendable
    {
        case installedVersions([String])
        case boundVersion

        var installedVersionValue: [String]?
        {
            if case .installedVersions(let versions) = self { return versions }
            return nil
        }
    }

    /// Get the whole package name struct
    public func getCompletePackageName() -> BrewPackageName
    {
        return self.internalName
    }

    /// The purpose of the tagged status change operation
    public enum TaggedStatusChangePurpose: String
    {
        /// Only load and apply the tagged status to packages
        ///
        /// For when the tagged packages are just being loaded and applied to the packages
        case justLoading = "loading"

        /// Change and persist the change.
        ///
        /// For when the user initiates the change.
        case actuallyChangingTheTaggedState = "actually changing the tagged state"
    }

    /// Change the tagged status of a package, and optionally persist that change in the database
    ///
    /// - Parameter purpose: The purpose of this operation
    @MainActor
    public mutating func changeTaggedStatus(purpose: TaggedStatusChangePurpose)
    {
        let packageName: String = self.name(withPrecision: .precise)

        AppConstants.shared.logger.debug("Will change the tagged status of package \(packageName) for the purpose of \(purpose.rawValue)")

        if purpose == .actuallyChangingTheTaggedState
        {
            let saveablePackageRepresentation: SavedTaggedPackage = .init(fullName: packageName)

            if !isTagged
            {
                AppConstants.shared.logger.debug("Will add package representation \(saveablePackageRepresentation.fullName) to the persistence container")

                saveablePackageRepresentation.saveSelfToDatabase()
            }
            else
            {
                AppConstants.shared.logger.debug("Will remove package \(saveablePackageRepresentation.fullName) from the persistence container")

                saveablePackageRepresentation.deleteSelfFromDatabase()
            }
        }

        isTagged.toggle()
    }

    public enum PinnedStatus
    {
        case pinned
        case unpinned
    }

    /// Toggle pinned status of the package.
    ///
    /// Optionally specify which status to change the package to.
    ///
    /// This function only changes the pinned status in the UI. Use the function ``performPinnedStatusChangeAction(appState:brewPackagesTracker:)`` to trigger a pinned status change in Homebrew.
    public mutating func changePinnedStatus(to status: PinnedStatus? = nil)
    {
        if let status
        {
            switch status
            {
            case .pinned:
                isPinned = true
            case .unpinned:
                isPinned = false
            }
        }
        else
        {
            isPinned.toggle()
        }
    }

    /// Perform a pinned status change in Homebrew.
    ///
    /// For changing the pinned status of the package in the UI, use the function ``changePinnedStatus(to:)``
    public func performPinnedStatusChangeAction(appState _: AppState, brewPackagesTracker: BrewPackagesTracker) async
    {
        if self.isPinned
        {
            let pinResult: [TerminalOutput] = await shellNonStreaming(AppConstants.shared.brewExecutablePath, ["unpin", self.name(withPrecision: .precise)])

            if pinResult.containsErrors
            {
                AppConstants.shared.logger.error("Error pinning: \(pinResult.standardErrors, privacy: .public)")
            }
        }
        else
        {
            let unpinResult: [TerminalOutput] = await shellNonStreaming(AppConstants.shared.brewExecutablePath, ["pin", self.name(withPrecision: .precise)])
            if unpinResult.containsErrors
            {
                AppConstants.shared.logger.error("Error unpinning: \(unpinResult.standardErrors, privacy: .public)")
            }
        }

        if let pinnedFormulaePath = AppConstants.shared.pinnedPackagesPath.formulaePath
        {
            await brewPackagesTracker.applyPinnedStatus(pinnedStatusApplicationType: .changePins(forNamesOfPinnedPackages: brewPackagesTracker.getNamesOfPinnedPackages(atPinnedPackagesPath: pinnedFormulaePath)))
        }
        else
        {
            AppConstants.shared.logger.debug("No Formulae left to pin - reset")
            await brewPackagesTracker.applyPinnedStatus(pinnedStatusApplicationType: .clear(forPinnedTrackerOfPackageType: .formula))
        }

        if let pinnedCasksPath = AppConstants.shared.pinnedPackagesPath.casksPath
        {
            await brewPackagesTracker.applyPinnedStatus(pinnedStatusApplicationType: .changePins(forNamesOfPinnedPackages: brewPackagesTracker.getNamesOfPinnedPackages(atPinnedPackagesPath: pinnedCasksPath)))
        }
        else
        {
            AppConstants.shared.logger.debug("No Casks left to pin - reset")
            await brewPackagesTracker.applyPinnedStatus(pinnedStatusApplicationType: .clear(forPinnedTrackerOfPackageType: .cask))
        }
    }

    public mutating func changeBeingModifiedStatus(to setState: Bool? = nil)
    {
        let packageName: String = self.name(withPrecision: .precise)

        AppConstants.shared.logger.debug("Will change the \"Being Modified\" status of package \(packageName)")

        if let setState
        {
            self.isBeingModified = setState
        }
        else
        {
            isBeingModified.toggle()
        }
    }

    /// Open the location of this package in Finder
    public func revealInFinder() throws
    {
        enum FinderRevealError: LocalizedError
        {
            case couldNotFindPackageInParent

            var errorDescription: String?
            {
                return String(localized: "error.finder-reveal.could-not-find-package-in-parent")
            }
        }

        var packageURL: URL?
        var packageLocationParent: URL
        {
            if type == .formula
            {
                return AppConstants.shared.brewCellarPath
            }
            else
            {
                return AppConstants.shared.brewCaskPath
            }
        }

        do
        {
            let contentsOfParentFolder: [URL] = try FileManager.default.contentsOfDirectory(at: packageLocationParent, includingPropertiesForKeys: [.isDirectoryKey])

            packageURL = contentsOfParentFolder.filter
            {
                $0.lastPathComponent.contains(self.name(withPrecision: .precise))
            }.first

            guard let packageURL
            else
            {
                throw FinderRevealError.couldNotFindPackageInParent
            }

            packageURL.revealInFinder(.openParentDirectoryAndHighlightTarget)
        }
        catch let finderRevealError
        {
            AppConstants.shared.logger.error("Failed while revealing package: \(finderRevealError.localizedDescription)")
            /// Play the error sound
            NSSound(named: "ping")?.play()
        }
    }

    // MARK: - Views

    @ViewBuilder
    public var previewSelfButton: some View
    {
        PreviewPackageButton(packageToPreview: .init(fromFullPackage: self))
    }

    @MainActor
    public func doubleClickAction() async
    {
        if self.isInstalled
        {
            Container.shared.navigationManager.resolve().openedScreen = .package(package: self)
        }
    }

    @ViewBuilder
    public var openDetailForSelfButton: some View
    {
        if isInstalled
        {
            OpenPackageDetailButton(packageToOpenDetailFor: self)
        }
        else
        {
            #if DEBUG
                Text(String("DEBUG: Detail for self button not available for packages that are not installed"))
            #endif
        }
    }

    // TODO: Implement the "Reveal in Finder" button in a reusable way
    @ViewBuilder
    public var revealSelfInFinderButton: some View
    {
        EmptyView()
    }
}

public extension BrewPackage
{
    func getInstallDateForInstalledVersions() async -> [(version: String, installDate: Date)]
    {
        var consolidatedVersionsWithInstallDates: [(version: String, installDate: Date)] = .init()
        
        guard let packageURL = self.url else {
            return .init()
        }
        
        for version in self.versions
        {
            let attr = try? FileManager.default.attributesOfItem(atPath: packageURL.appending(component: version).path)
            
            if let attr
            {
                let installDate: Date? = attr[FileAttributeKey.creationDate] as? Date
                
                if let installDate
                {
                    consolidatedVersionsWithInstallDates.append((version: version, installDate: installDate))
                }
            }
        }
        
        return consolidatedVersionsWithInstallDates
    }
}

/// Convert between ``MinimalHomebrewPackage`` and ``BrewPackage``
public extension BrewPackage
{
    init?(using minimalPackage: MinimalHomebrewPackage?)
    {
        guard let minimalPackage = minimalPackage else { return nil }

        self.init(
            rawName: minimalPackage.name(withPrecision: .precise),
            type: minimalPackage.type,
            installedOn: minimalPackage.installedOn,
            versions: [],
            url: nil,
            executableURL: nil,
            sizeInBytes: nil,
            downloadCount: nil
        )
    }
}

public extension FormatStyle where Self == Date.FormatStyle
{
    static var packageInstallationStyle: Self
    {
        dateTime.day().month(.wide).year().weekday(.wide).hour().minute()
    }
}
