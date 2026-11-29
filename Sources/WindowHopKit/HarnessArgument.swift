/// A development flag that takes a value, such as `--render-ui <directory>`.
/// A flag given without its value, or with an empty one (an unset shell
/// variable), is an error the harness reports: it must never fall through to
/// launching the app, which opened WindowHop on the owner's screen (#180).
public enum HarnessArgument: Equatable, Sendable {
    case absent
    case missingValue
    case value(String)

    public static func parse(_ flag: String, in arguments: [String]) -> HarnessArgument {
        guard let index = arguments.firstIndex(of: flag) else { return .absent }
        let next = index + 1
        guard next < arguments.count, !arguments[next].isEmpty, !arguments[next].hasPrefix("--")
        else { return .missingValue }
        return .value(arguments[next])
    }
}
