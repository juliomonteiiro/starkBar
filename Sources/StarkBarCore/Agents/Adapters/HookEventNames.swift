import Foundation

enum HookEventNames {
    static func kind(for eventName: String) -> AssistantEventKind? {
        switch eventName {
        case "SessionStart", "sessionStart":
            return .sessionStart
        case "UserPromptSubmit", "beforeSubmitPrompt":
            return .promptSubmitted
        case "PreToolUse", "preToolUse":
            return .toolStarted
        case "PostToolUse", "postToolUse":
            return .toolFinished
        case "PostToolUseFailure", "postToolUseFailure":
            return .toolFailed
        case "SubagentStart", "subagentStart":
            return .subagentStarted
        case "SubagentStop", "subagentStop":
            return .subagentStopped
        case "PermissionRequest":
            return .permissionRequested
        case "Notification":
            return .notification
        case "Stop", "stop":
            return .turnCompleted
        case "StopFailure":
            return .turnFailed
        case "Interrupt":
            return .turnAborted
        case "SessionEnd", "sessionEnd":
            return .sessionEnded
        default:
            return nil
        }
    }
}
