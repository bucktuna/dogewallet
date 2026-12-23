import Foundation

public enum HTTPErrorBody {
    public static let maxReasonChars = 160

    public static func message(code: Int, body: String) -> String {
        if let reason = extractReason(body), !reason.isEmpty {
            return "HTTP \(code) from wallet API: \(reason)"
        }
        return "HTTP \(code) from wallet API"
    }

    public static func extractReason(_ body: String) -> String? {
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return sanitize(parseJSONReason(trimmed) ?? trimmed)
    }

    public static func sanitize(_ text: String) -> String? {
        var cleaned = ""
        cleaned.reserveCapacity(text.count)
        for scalar in text.unicodeScalars {
            if scalar.value < 0x20 || scalar.value == 0x7F {
                if !cleaned.isEmpty && cleaned.last != Character(" ") {
                    cleaned.append(" ")
                }
            } else {
                cleaned.unicodeScalars.append(scalar)
            }
        }
        let collapsed = cleaned
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: " +", with: " ", options: .regularExpression)
        guard !collapsed.isEmpty else { return nil }
        if collapsed.count <= maxReasonChars { return collapsed }
        return String(collapsed.prefix(maxReasonChars))
    }

    private static func parseJSONReason(_ text: String) -> String? {
        guard let data = text.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        if let error = json["error"] as? String, !error.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return error
        }
        if let errors = json["errors"] as? [Any] {
            let parts = errors.compactMap { item -> String? in
                if let text = item as? String, !text.isEmpty { return text }
                if let object = item as? [String: Any], let text = object["error"] as? String, !text.isEmpty {
                    return text
                }
                return nil
            }
            if !parts.isEmpty { return parts.joined(separator: "; ") }
        }
        if let errors = json["errors"] as? String, !errors.isEmpty {
            return errors
        }
        return nil
    }
}
