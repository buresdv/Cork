//
//  Cancellable Terminal Process Manager.swift
//  CorkTerminalFunctions
//
//  Created by David Bureš - P on 15.12.2026.
//

import Foundation

open class CancellableTerminalProcessManager
{
    public init(managedProcess: Process? = nil) {
        self.managedProcess = managedProcess
    }
    
    public var managedProcess: Process?

    deinit
    {
        cancel()
    }

    @discardableResult
    public func cancel() -> Bool {
        guard let managedProcess else { return false }
        managedProcess.terminate()
        self.managedProcess = nil
        return true
    }
}
