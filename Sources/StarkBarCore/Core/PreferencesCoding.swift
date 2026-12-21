import Foundation

extension KeyedDecodingContainer {
    func decodeTolerantly<Value: Decodable>(_ type: Value.Type, forKey key: Key) -> Value? {
        guard let decoded = try? decodeIfPresent(type, forKey: key) else {
            return nil
        }
        return decoded
    }
}
