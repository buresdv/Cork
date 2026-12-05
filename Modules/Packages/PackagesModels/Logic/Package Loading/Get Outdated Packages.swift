//
//  Get Outdated Packages.swift
//  Cork
//
//  Created by David Bureš on 21.06.2024.
//

import CorkModels
import CorkShared
import CorkTerminalFunctions
import Foundation
import SwiftUI

public enum OutdatedPackageRetrievalError: LocalizedError
{
    case homeNotSet, couldNotDecodeCommandOutput(String), otherError(String)

    public var errorDescription: String?
    {
        switch self
        {
        case .homeNotSet:
            return String(localized: "error.outdated-packages.home-not-set")
        case .couldNotDecodeCommandOutput(let string):
            return String(localized: "error.outdated-packages.could-not-decode-command-output.\(string)")
        case .otherError(let string):
            return String(localized: "error.outdated-packages.other-error.\(string)")
        }
    }
}

public extension OutdatedPackagesTracker
{
    /// This struct alows us to parse the JSON output of the outdated package function. It is not used outside this function
    fileprivate struct OutdatedPackageCommandOutput: Codable
    {
        struct Formulae: Codable
        {
            /// The name of the outdated package
            let name: String
            /// The installed versions, i.e. the outdated version
            let installedVersions: [String]
            /// The upstream version, i.e. the most up-to-date version
            let currentVersion: String
            let pinned: Bool
            let pinnedVersion: String?
        }

        struct Casks: Codable
        {
            /// The name of the outdated package
            let name: String
            /// The installed versions, i.e. the outdated version
            let installedVersions: [String]
            /// The upstream version, i.e. the most up-to-date version
            let currentVersion: String
        }

        let formulae: [Formulae]
        let casks: [Casks]
    }

    func getOutdatedPackages(brewPackagesTracker: BrewPackagesTracker) async throws
    {
        /// ``Set<OutdatedPackage>`` that holds packages whose updates are managed by Homebrew
        let outdatedPackagesNonGreedy: Set<OutdatedPackage> = try await getOutdatedPackagesInternal(brewPackagesTracker: brewPackagesTracker, forUpdatingType: .homebrew)

        /// ``Set<OutdatedPackage>`` that holds packages whose updates are managed by Homebrew, plus those that are not
        let outdatedPackagesGreedy: Set<OutdatedPackage> = try await getOutdatedPackagesInternal(brewPackagesTracker: brewPackagesTracker, forUpdatingType: .selfUpdating)

        print("Contents of non-greedy update checker: \(outdatedPackagesNonGreedy.map { $0.package.name(withPrecision: .precise) }), \(outdatedPackagesNonGreedy.count)")
        print("Contents of greedy update checker: \(outdatedPackagesGreedy.map { $0.package.name(withPrecision: .precise) }), \(outdatedPackagesGreedy.count)")

        /// This includes only those packages that are greedy
        let difference: Set<OutdatedPackage> = outdatedPackagesGreedy.subtracting(outdatedPackagesNonGreedy)
        
        let allOutdatedPackages: Set<OutdatedPackage> = outdatedPackagesNonGreedy.union(difference)
        
        AppConstants.shared.logger.debug("All outdated packages: \(allOutdatedPackages.map({ $0.package.name(withPrecision: .precise) })) - \(allOutdatedPackages.count)")
        
        self.outdatedPackages = await allOutdatedPackages.subtracting(self.getOutdatedPackagesThatArePinned(brewPackagesTracker: brewPackagesTracker, loadedOutdatedPackages: allOutdatedPackages))
    }

    /// Load outdated packages into the outdated package tracker
    private nonisolated
    func getOutdatedPackagesInternal(
        brewPackagesTracker: BrewPackagesTracker,
        forUpdatingType updatingType: OutdatedPackage.PackageUpdatingType
    ) async throws -> Set<OutdatedPackage>
    {
        // First, we have to pull the newest updates
        await shellNonStreaming(AppConstants.shared.brewExecutablePath, ["update"])

        // Then we can get the updating under way
        /// Introduces an empty argument in case the updating is non-greedy
        let rawOutput: [TerminalOutput] = await shellNonStreaming(AppConstants.shared.brewExecutablePath, ["outdated", updatingType.argument, "--json=v2"])

        AppConstants.shared.logger.debug("""
                Output of outdated packages retrieval: 
                    Standard output: \(rawOutput.standardOutputs)
                    Standard error: \(rawOutput.standardErrors)
        """)

        // MARK: - Error checking

        var consolidatedWarnings: [TerminalOutput]?
        
        if rawOutput.contains("HOME must be set", in: .standardErrors)
        {
            AppConstants.shared.logger.error("Encountered HOME error")
            throw OutdatedPackageRetrievalError.homeNotSet
        }

        if rawOutput.containsErrors
        {
            AppConstants.shared.logger.error("Standard error for package updating is not empty: \(rawOutput.standardErrors), try to show it to the user")
            
            consolidatedWarnings = rawOutput.standardErrorsPreservingType
        }

        // MARK: - Decoding

        let outdatedPackagesOutputDecoder: JSONDecoder = {
            let decoder: JSONDecoder = .init()
            decoder.keyDecodingStrategy = .convertFromSnakeCase

            return decoder
        }()

        do
        {
            guard let decodableOutput: Data = rawOutput.getJsonFromOutput(failOnAnyErrorsPresent: false)
            else
            {
                AppConstants.shared.logger.error("Could not convert raw output of decoding function to data for the decoder")

                throw OutdatedPackageRetrievalError.otherError("There was a failure encoding data")
            }
            let rawDecodedOutdatedPackages: OutdatedPackageCommandOutput = try outdatedPackagesOutputDecoder.decode(OutdatedPackageCommandOutput.self, from: decodableOutput)

            // MARK: - Outdated package matching

            async let finalOutdatedFormulae: Set<OutdatedPackage> = await OutdatedPackagesTracker.getOutdatedFormulae(from: rawDecodedOutdatedPackages.formulae, brewPackagesTracker: brewPackagesTracker, forUpdatingType: updatingType)
            async let finalOutdatedCasks: Set<OutdatedPackage> = await OutdatedPackagesTracker.getOutdatedCasks(from: rawDecodedOutdatedPackages.casks, brewPackagesTracker: brewPackagesTracker, forUpdatingType: updatingType)

            if let consolidatedWarnings
            {
                await self.setNonCriticalWarnings(to: consolidatedWarnings)
            }
            
            return await finalOutdatedFormulae.union(finalOutdatedCasks)
        }
        catch let decodingError
        {
            AppConstants.shared.logger.error("There was an error decoding the outdated package retrieval output: \(decodingError.localizedDescription, privacy: .public)\n\(decodingError, privacy: .public)")
            throw OutdatedPackageRetrievalError.couldNotDecodeCommandOutput(decodingError.localizedDescription)
        }
    }
    
    // TODO: Make this automatic & reactive
    /// Get those packages that are pinned, since those can't be updated
    private nonisolated
    func getOutdatedPackagesThatArePinned(
        brewPackagesTracker: BrewPackagesTracker,
        loadedOutdatedPackages: Set<OutdatedPackage>
    ) async -> Set<OutdatedPackage>
    {
        let pinnedFormulaeNames: Set<BrewPackageName> = Set(await brewPackagesTracker.successfullyLoadedFormulae.filter({ $0.isPinned }).map({ $0.getCompletePackageName() }))
        
        let pinnedCasksNames: Set<BrewPackageName> = Set(await brewPackagesTracker.successfullyLoadedCasks.filter({ $0.isPinned }).map({ $0.getCompletePackageName() }))

        let consolidatedPinnedOutdatedPackages = loadedOutdatedPackages.filter({ pinnedFormulaeNames.contains($0.package.getCompletePackageName()) }).union(loadedOutdatedPackages.filter({ pinnedCasksNames.contains($0.package.getCompletePackageName()) }))
        
        AppConstants.shared.logger.debug("Consolidated pinned outdated packages: \(consolidatedPinnedOutdatedPackages.map({ $0.package.name(withPrecision: .precise) }))")
        
        return consolidatedPinnedOutdatedPackages
    }

    // MARK: - Helper functions

    private static
    func getOutdatedFormulae(
        from intermediaryArray: [OutdatedPackageCommandOutput.Formulae],
        brewPackagesTracker: BrewPackagesTracker,
        forUpdatingType updatingType: OutdatedPackage.PackageUpdatingType
    ) async -> Set<OutdatedPackage>
    {
        var finalOutdatedFormulaTracker: Set<OutdatedPackage> = .init()

        for outdatedFormula in intermediaryArray
        {
            if let foundOutdatedFormula = brewPackagesTracker.successfullyLoadedFormulae.first(where: { $0.name(withPrecision: .precise) == outdatedFormula.name })
            {
                finalOutdatedFormulaTracker.insert(
                    .init(
                        package: foundOutdatedFormula,
                        installedVersions: outdatedFormula.installedVersions,
                        newerVersion: outdatedFormula.currentVersion,
                        updatingManagedBy: updatingType
                    )
                )
            }
        }

        return finalOutdatedFormulaTracker
    }

    private static
    func getOutdatedCasks(from intermediaryArray: [OutdatedPackageCommandOutput.Casks], brewPackagesTracker: BrewPackagesTracker, forUpdatingType updatingType: OutdatedPackage.PackageUpdatingType) async -> Set<OutdatedPackage>
    {
        var finalOutdatedCaskTracker: Set<OutdatedPackage> = .init()

        for outdatedCask in intermediaryArray
        {
            if let foundOutdatedCask = brewPackagesTracker.successfullyLoadedCasks.first(where: { $0.name(withPrecision: .precise) == outdatedCask.name })
            {
                finalOutdatedCaskTracker.insert(
                    .init(
                        package: foundOutdatedCask,
                        installedVersions: outdatedCask.installedVersions,
                        newerVersion: outdatedCask.currentVersion,
                        updatingManagedBy: updatingType
                    )
                )
            }
        }

        return finalOutdatedCaskTracker
    }
}
