import AppKit
import Foundation
import StarkBarCore

let configuration = AppConfiguration.parse(arguments: CommandLine.arguments)

MainActor.assumeIsolated {
    StarkBarRuntime.run(configuration: configuration)
}
