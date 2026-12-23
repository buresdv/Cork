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
    case askingForRemnantRemovalPermission(remnant: Application)
    case installing
    case finished
    case failed(outputs: [TerminalOutput])
}
