// Sends one command to a running Quitter launched with QUITTER_QA=1.
import Foundation
let command = CommandLine.arguments.dropFirst().joined(separator: " ")
DistributedNotificationCenter.default().postNotificationName(
    Notification.Name("com.macloving.quitter.qa"), object: command, userInfo: nil, deliverImmediately: true)
