import Foundation

/// Dual stdout + Documents/af_qa_logs.txt logger for the scenario runner.
enum AfQALogger {
    private static let fileName = "af_qa_logs.txt"
    private static let queue = DispatchQueue(label: "af.qa.logger")

    static func reset() {
        queue.sync {
            guard let url = fileURL() else { return }
            try? Data().write(to: url, options: .atomic)
        }
    }

    static func log(_ message: String) {
        print(message)
        queue.async {
            guard let url = fileURL() else { return }
            let data = (message + "\n").data(using: .utf8) ?? Data()
            if FileManager.default.fileExists(atPath: url.path) {
                if let handle = try? FileHandle(forWritingTo: url) {
                    defer { try? handle.close() }
                    try? handle.seekToEnd()
                    try? handle.write(contentsOf: data)
                }
            } else {
                try? data.write(to: url, options: .atomic)
            }
        }
    }

    private static func fileURL() -> URL? {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?
            .appendingPathComponent(fileName)
    }
}
