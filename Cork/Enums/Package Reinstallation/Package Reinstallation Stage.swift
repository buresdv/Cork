//
//  Package Reinstallation Stage.swift
//  Cork
//
//  Created by David Bureš on 04.04.2023.
//

import Foundation
import CorkTerminalFunctions
import ApplicationInspector

enum PackageReinstallationStage
{
    enum RemnantDiscoveryResult
    {
        case remnantIsActuallyBrokenAsExpected(url: URL, unlinkedExecutableInVersionFolder: URL)
        case remnantIsAWorkingAppSoWeProbablyGotTheWrongExecutable(app: Application)
    }
    
    case lookingForPotentialRemnants
    case askingForRemnantRemovalPermission(remnantDiscoveryResult: RemnantDiscoveryResult)
    case installing
    case finished
    case failed(outputs: [TerminalOutput])
}
