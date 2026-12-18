//
//  Reinstall Package.swift
//  Cork
//
//  Created by David Bureš on 04.04.2023.
//

import ApplicationInspector
import CorkModels
import CorkShared
import CorkTerminalFunctions
import FactoryKit
import Foundation
import SwiftUI

struct ReinstallCorruptedPackageView: View
{
    @Observable
    class ReinstallProgressTracker: CancellableTerminalProcessManager, @MainActor TerminalOutputStreamable
    {
        @Injected(\.appConstants) @ObservationIgnored var appConstants

        let corruptedPackage: CorruptedPackage

        var outputs: [CorkTerminalFunctions.TerminalOutput]

        var isStreamedOutputExpanded: Bool = false

        var corruptedPackageReinstallationStage: PackageReinstallationStage

        public init(corruptedPackage: CorruptedPackage)
        {
            self.outputs = .init()
            self.isStreamedOutputExpanded = false
            self.corruptedPackage = corruptedPackage
            self.corruptedPackageReinstallationStage = .installing

            super.init()
        }

        private
        func checkIfApplicationRemnantInApplicationsFolderWouldBlockRepair() -> Bool
        {
            if self.corruptedPackage.url.packageType == .cask
            {
                return false
            }
            else
            {
                return false
            }
        }

        enum CaskRemnantRemovalResult
        {
            case remnantRelinked
            case remnantRemoved
        }

        enum CaskRemnantRemovalError: LocalizedError
        {
            case moreThanOnePotentialRemnant(remnants: [URL])
            case couldNotRemoveRemnant(URL, error: String)
        }

        enum CaskExecutableDiscoveryError: LocalizedError
        {
            case packageIsNotCask
            case couldNotReadFolder(URL, error: String)
            case nothingInVersionsFolder
            case tooManyVersionsInPackageFolder
            case tooManyFilesInVersionsFolder
            case expectedExecutableIsNotAnExecutable
        }

        /// Search through the Cask folder to see if there are any unlinked executables
        private
        func lookForUnlinkedCaskExecutablesInItsCaskDirectory(caskURL: URL) throws(CaskExecutableDiscoveryError) -> URL
        {
            guard corruptedPackage.url.packageType == .cask
            else
            {
                appConstants.logger.info("Corrupted package \(self.corruptedPackage.name) is not a cask - will not try to look for any remnants")
                throw .packageIsNotCask
            }

            do
            {
                let contentsOfPackageFolder: [URL] = try FileManager.default.contentsOfDirectory(at: corruptedPackage.url, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])

                guard !contentsOfPackageFolder.isEmpty
                else
                {
                    appConstants.logger.info("There is nothing in the package folder - skip")
                    throw CaskExecutableDiscoveryError.nothingInVersionsFolder
                }

                guard contentsOfPackageFolder.count == 1, let versionFolder: URL = contentsOfPackageFolder.first
                else
                {
                    throw CaskExecutableDiscoveryError.tooManyVersionsInPackageFolder
                }

                /// This gives us the actual executable
                let contentsOfVersionFolder: [URL] = try FileManager.default.contentsOfDirectory(at: versionFolder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])

                /// Make sure there is actually just an executable in there
                guard contentsOfVersionFolder.count == 1, let potentialExecutable: URL = contentsOfVersionFolder.first
                else
                {
                    throw CaskExecutableDiscoveryError.tooManyFilesInVersionsFolder
                }

                /// Make sure that it's not a symlink - if it is, the Cask is actually linked and we shouldn't delete anything
                guard let isSymlink = potentialExecutable.isSymlink(), !isSymlink
                else
                {
                    throw CaskExecutableDiscoveryError.expectedExecutableIsNotAnExecutable
                }

                /// Make sure this is actually an `.app`
                guard potentialExecutable.pathExtension == "app"
                else
                {
                    throw CaskExecutableDiscoveryError.expectedExecutableIsNotAnExecutable
                }

                return potentialExecutable
            }
            catch let packageFolderReadingError
            {
                throw .couldNotReadFolder(caskURL, error: packageFolderReadingError.localizedDescription)
            }
        }

        /// If applicable, try to remove any potentially blocking broken applications in the `Applications` folder
        private
        func removeBlockingRemnantFromApplicationsFolder(discoveredCaskExecutable: URL) throws(CaskRemnantRemovalError)
        {
            guard corruptedPackage.url.packageType == .cask
            else
            {
                appConstants.logger.info("Corrupted package \(self.corruptedPackage.name) is not a cask - will not try to look for any remnants")
                return
            }

            /// Now let's see if it is in the Applications directory
            do
            {
                let contentsOfApplicationsFolder: [URL] = try FileManager.default.contentsOfDirectory(at: .applicationDirectory, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])

                let foundPotentialAppsInApplicationsFolder: [URL] = contentsOfApplicationsFolder.filter { $0.lastPathComponent == potentialExecutable.lastPathComponent }

                if foundPotentialAppsInApplicationsFolder.count == 1, let foundAppInApplicationsFolder = foundPotentialAppsInApplicationsFolder.first
                { /// Only one candidate available - proceed
                    print(foundAppInApplicationsFolder)

                    do
                    {
                        try FileManager.default.removeItem(at: foundAppInApplicationsFolder)

                        return
                    }
                    catch let remnantRemovalError
                    {
                        appConstants.logger.error("Could not remove remnant at \(foundAppInApplicationsFolder): \(remnantRemovalError.localizedDescription)")

                        throw CaskRemnantRemovalError.couldNotRemoveRemnant(foundAppInApplicationsFolder, error: remnantRemovalError.localizedDescription)
                    }
                }
                else if foundPotentialAppsInApplicationsFolder.isEmpty
                {
                    appConstants.logger.info("There are no potential remnants in the Applications folder - will not clean anything up")

                    return
                }
                else
                { /// Multiple candidates available - error out
                    appConstants.logger.error("Too many remnants: \(foundPotentialAppsInApplicationsFolder)")

                    throw CaskRemnantRemovalError.moreThanOnePotentialRemnant(remnants: foundPotentialAppsInApplicationsFolder)
                }
            }
            catch let applicationsDirectoryReadingError
            {
                throw CaskRemnantRemovalError.couldNotReadFolder(.applicationDirectory, error: applicationsDirectoryReadingError.localizedDescription)
            }
        }

        private func relinkExistingDownloadedExecutable() throws
        {
            
        }

        @MainActor
        func reinstallPackage(packageToReinstall: CorruptedPackage) async
        {
            try? removeBlockingRemnantFromApplicationsFolder()

            let (stream, process): (AsyncStream<TerminalOutput>, Process) = await shell(AppConstants.shared.brewExecutablePath, ["reinstall", packageToReinstall.name])

            managedProcess = process

            var consolidatedErrors: [TerminalOutput] = .init()

            for await output in stream
            {
                self.insertOutput(output)

                switch output
                {
                case .standardOutput(let terminalOutputLine):
                    appConstants.logger.info("Reinstall process output: \(terminalOutputLine)")
                case .standardError(let terminalOutputLine):
                    consolidatedErrors.append(.standardError(terminalOutputLine))
                }
            }

            if consolidatedErrors.isEmpty
            {
                self.corruptedPackageReinstallationStage = .finished
            }
            else
            {
                self.corruptedPackageReinstallationStage = .failed(outputs: consolidatedErrors)
            }
        }
    }

    @Environment(\.dismiss) var dismiss: DismissAction

    @InjectedObservable(\.appState) var appState: AppState
    @Environment(BrewPackagesTracker.self) var brewPackagesTracker: BrewPackagesTracker
    @InjectedObservable(\.cachedDownloadsTracker) var cachedDownloadsTracker: CachedDownloadsTracker

    let corruptedPackageToReinstall: CorruptedPackage

    @State private var reinstallProgressTracker: ReinstallProgressTracker

    init(corruptedPackageToReinstall: CorruptedPackage)
    {
        self.corruptedPackageToReinstall = corruptedPackageToReinstall
        _reinstallProgressTracker = State(initialValue: .init(corruptedPackage: corruptedPackageToReinstall))
    }

    var body: some View
    {
        NavigationStack
        {
            switch reinstallProgressTracker.corruptedPackageReinstallationStage
            {
            case .installing:
                ProgressView
                {
                    VStack(alignment: .leading)
                    {
                        Text("repair-package.repair-process-\(corruptedPackageToReinstall.name)")

                        SubtitleText(text: "repair-package.repair-length.explanation")

                        reinstallProgressTracker.streamedOutputsDisplay
                    }
                }
                .progressViewStyle(.linear)
                .padding()
                .toolbar
                {
                    ToolbarItem(placement: .cancellationAction)
                    {
                        Button
                        {
                            dismiss()
                        } label: {
                            Text("action.cancel")
                        }
                    }
                }
                .task
                {
                    await reinstallProgressTracker.reinstallPackage(packageToReinstall: corruptedPackageToReinstall)
                }

            case .finished:
                DisappearableSheet
                {
                    ComplexWithImage(image: .init(systemName: "checkmark.seal"))
                    {
                        HeadlineWithSubheadline(
                            headline: "repair-package.repairing-finished.headline-\(corruptedPackageToReinstall.name)",
                            subheadline: "repair-package.repairing-finished.subheadline",
                            alignment: .leading
                        )
                    }
                    .task
                    {
                        await brewPackagesTracker.synchronizeInstalledPackages()
                    }
                }
                .padding()
                .fixedSize()
            case .failed(let errorOutputs):
                errorOutputs.outputView
            }
        }
    }
}
