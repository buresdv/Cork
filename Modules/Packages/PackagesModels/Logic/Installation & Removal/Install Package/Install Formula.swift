//
//  Install Formula.swift
//  Cork
//
//  Created by David Bureš on 28.04.2026.
//

import CorkShared
import CorkTerminalFunctions
import Foundation

extension InstallationProgressTracker
{
    @MainActor
    func installFormula(
        _ formulaToInstall: MinimalHomebrewPackage
    ) async throws(InstallationError)
    {
        AppConstants.shared.logger.info("Package is Formula")
        AppConstants.shared.logger.debug("Installing package \(formulaToInstall.name(withPrecision: .precise), privacy: .public)")

        var packageDependencies: [String] = .init()

        let (stream, process): (AsyncStream<TerminalOutput>, Process) = await shell(AppConstants.shared.brewExecutablePath, ["install", formulaToInstall.name(withPrecision: .precise)])
        installationProcess = process

        var consolidatedUnimplementedOutput: [TerminalOutput] = .init()
        var installError: InstallationError.ImplementedError.FormulaInstallError?

        let ignoredOutputs: [any RegexComponent] = [
            // Would install \d formula/
        ]

        /// These child progresses have to be here so the progress can move in a more granual way, instead of being stuck
        var dependencyDownloadProgress: Progress?
        var dependencyInstallProgress: Progress?

        for await output in stream
        {
            // Check if the line isn't ignorable
            guard !output.description.containsElementFromArray(ignoredOutputs)
            else
            {
                AppConstants.shared.logger.info("Hit ignored output: \(output.description)")
                continue
            }

            self.insertOutput(output)

            switch output
            {
            case .standardOutput(let outputLine):

                AppConstants.shared.logger.debug("Package install line out: \(outputLine, privacy: .public)")

                AppConstants.shared.logger.info("Does the line contain an element from the array? \(outputLine.rawOutput.containsElementFromArray(packageDependencies), privacy: .public)")

                if outputLine.rawOutput.contains(/Would install \d dependencies for/)
                {
                    AppConstants.shared.logger.info("Will get the dependencies!")

                    /// Expected output:
                    /// ==> Would install 1 formula:
                    /// fontforge 20251009_3 (5.8MB)
                    /// ==> Would install 3 dependencies for fontforge:
                    /// libspiro         20261208
                    /// libuninameslist  20261216
                    /// woff2            1.0.3
                    /// ==> Would upgrade 9 dependencies for fontforge:
                    /// glib         2.90.1 -> 2.90.2
                    /// libx11       1.8.13 -> 1.8.14
                    /// libxrender   0.9.12 -> 0.9.13
                    /// xz           5.8.4  -> 5.8.5
                    /// fribidi      1.0.17 -> 1.0.18
                    /// harfbuzz     14.6.0 -> 15.2.0
                    /// pango        1.58.2 -> 1.59.0
                    /// sqlite       3.54.1 -> 3.55.0
                    /// python@3.15  3.15.0 -> 3.15.3
                    let matchedDependencies: [String] = outputLine.rawOutput
                        .components(separatedBy: .newlines) // Split the thing into newlines
                        .drop(while: { !$0.contains(/Would install \d+ dependencies for/) }) // Keep deleting until it encounters the line "Would install x dependencies for"
                        .dropFirst() // Remove the line above from the lookup
                        .prefix(while: { !$0.hasPrefix("==>") }) // Remove whatever is after "Would upgrade"
                        .compactMap { $0.split(whereSeparator: \.isWhitespace).first } // Split by spacers in output & get package name & remove nil lines
                        .map(String.init) // Substring to String

                    AppConstants.shared.logger.info("Got these dependencies: \(matchedDependencies)")

                    packageDependencies = matchedDependencies

                    self.numberOfPackageDependencies = packageDependencies.count

                    self.installProgress.completedUnitCount = 1

                    if !packageDependencies.isEmpty
                    {
                        dependencyDownloadProgress = .init(
                            parent: self.installProgress,
                            percentageOfParentToTakeUp: 20,
                            totalItemsOfThisProgress: packageDependencies.count
                        )
                    }
                }
                else if outputLine.rawOutput.contains("Fetching downloads for:")
                {
                    AppConstants.shared.logger.info("Will download package!")

                    self.installStage = .formula(.downloadingPackage(package: formulaToInstall))

                    dependencyInstallProgress = nil
                    self.installProgress.completedUnitCount = 3
                }
                else if outputLine.rawOutput.contains("Installing dependencies") || outputLine.rawOutput.contains("Installing \(formulaToInstall.name(withPrecision: .precise)) dependency") || outputLine.rawOutput.contains("Pouring") && outputLine.rawOutput.containsElementFromArray(packageDependencies)
                {
                    AppConstants.shared.logger.info("Will install dependencies!")
                    self.installStage = .formula(.installingDependencies(dependencyName: "", dependencyNumber: self.numberInLineOfPackageCurrentlyBeingInstalled + 1, totalNumberOfDependencies: packageDependencies.count))

                    // Increment by 1 for each package that finished installing
                    self.numberInLineOfPackageCurrentlyBeingInstalled = self.numberInLineOfPackageCurrentlyBeingInstalled + 1
                    AppConstants.shared.logger.info("Installing dependency \(self.numberInLineOfPackageCurrentlyBeingInstalled) of \(packageDependencies.count)")

                    if dependencyDownloadProgress != nil
                    {
                        dependencyDownloadProgress = nil // This makes seemingly no sense, but without this, the progress can overflow way above 100%. No clue why
                        self.installProgress.completedUnitCount = 2

                        dependencyInstallProgress = .init(
                            parent: self.installProgress,
                            percentageOfParentToTakeUp: 20,
                            totalItemsOfThisProgress: packageDependencies.count
                        )
                    }

                    if let dependencyInstallProgress
                    {
                        dependencyInstallProgress.completedUnitCount = Int64(self.numberInLineOfPackageCurrentlyBeingInstalled)
                    }
                }
                else if outputLine.rawOutput.contains("Already downloaded") || (outputLine.rawOutput.contains("Fetching") && outputLine.rawOutput.containsElementFromArray(packageDependencies))
                {
                    guard !packageDependencies.isEmpty
                    else
                    {
                        AppConstants.shared.logger.warning("Falsely jumped into dependency install branch - inspect error")

                        continue
                    }
                    AppConstants.shared.logger.info("Will fetch dependencies!")
                    self.installStage = .formula(.downloadingDependencies(dependencyName: ""))

                    self.numberInLineOfPackageCurrentlyBeingFetched = self.numberInLineOfPackageCurrentlyBeingFetched + 1

                    AppConstants.shared.logger.info("Fetching dependency \(self.numberInLineOfPackageCurrentlyBeingFetched) of \(packageDependencies.count)")

                    if let dependencyDownloadProgress
                    {
                        dependencyDownloadProgress.completedUnitCount = Int64(self.numberInLineOfPackageCurrentlyBeingFetched)
                    }
                }
                else if outputLine.rawOutput.contains("Fetching \(formulaToInstall.name(withPrecision: .precise))") || outputLine.rawOutput.contains("Installing \(formulaToInstall.name(withPrecision: .precise))") || outputLine.rawOutput.contains("Pouring") && outputLine.rawOutput.contains(formulaToInstall.name(withPrecision: .general))
                {
                    AppConstants.shared.logger.info("Will install package itself!")

                    self.installStage = .formula(.installingPackage(package: formulaToInstall))

                    dependencyInstallProgress = nil
                    self.installProgress.completedUnitCount = 4
                }
                else
                {
                    if !output.description.containsAny(of: ["Downloading bottle manifests"])
                    {
                        consolidatedUnimplementedOutput.append(output)
                    }
                    else
                    {
                        AppConstants.shared.logger.info("Hit disqualifying output: \(output.description)")
                    }
                }

            case .standardError(let errorLine):
                AppConstants.shared.logger.error("Errored out: \(errorLine, privacy: .public)")

                if errorLine.rawOutput.contains("a password is required")
                {
                    AppConstants.shared.logger.warning("Install requires sudo")

                    installError = .implemented(.requiresSudoPassword)
                }
                else if errorLine.rawOutput.contains("Fetching downloads for:") || errorLine.rawOutput.contains("Downloading bottle manifests")
                {
                    // This is duplicated in the standard cases verbatim because this line is sometimes in STDOUT, sometimes in STDERR
                    AppConstants.shared.logger.info("Will download package!")

                    self.installStage = .formula(.downloadingPackage(package: formulaToInstall))

                    dependencyInstallProgress = nil
                    self.installProgress.completedUnitCount = 3
                }
                else
                {
                    AppConstants.shared.logger.warning("Install encountered an unimplemented error")

                    consolidatedUnimplementedOutput.append(.standardError(errorLine))
                }
            }

            switch self.installStage
            {
            case .formula(let standardCase):
                AppConstants.shared.logger.debug("Will set under bar text to \(standardCase.stageDescription)")
                self.installProgress.setText(to: .belowBar(standardCase.stageDescription))
            case .cask:
                return
            }

            AppConstants.shared.logger.debug("Current installation stage: \(String(describing: self.installStage))")
        }

        AppConstants.shared.logger.info("""
        Installer result:
        - Fatal install errors: \(installError)
        - Consolidated unimplemented outputs: \(consolidatedUnimplementedOutput)
        """)

        if let installError
        {
            print("Install process will throw error: \(installError)")

            throw .implemented(.couldNotInstallFormula(installError))
        }

        if !consolidatedUnimplementedOutput.isEmpty
        {
            throw .implemented(.containedUnexpectedOutputs(unexpectedOutputs: consolidatedUnimplementedOutput))
        }

        self.installProgress.completedUnitCount = self.installProgress.totalUnitCount
    }
}
