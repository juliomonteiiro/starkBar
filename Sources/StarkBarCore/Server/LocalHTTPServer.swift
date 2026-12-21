import Foundation
import Network

enum LocalHTTPServerError: Error {
    case invalidPort
    case failedToStart(String)
}

enum LocalHTTPServerState: Equatable, Sendable {
    case stopped
    case starting
    case running
    case failed(String)
}

final class LocalHTTPServer: @unchecked Sendable {
    static let loopbackHost = "127.0.0.1"
    static let maxConnections = 32
    static let defaultIdleTimeout: TimeInterval = 2
    static let defaultRetryDelay: TimeInterval = 1

    private let queue = DispatchQueue(label: "com.starkbar.app.http")
    private let lock = NSLock()
    private let configuredPort: UInt16
    private let retryDelay: TimeInterval
    fileprivate let idleTimeout: TimeInterval
    private var listener: NWListener?
    private var boundPort: UInt16?
    private var currentState = LocalHTTPServerState.stopped
    private var eventHandler: (@Sendable (AgentSource, Data) -> Void)?
    private var stateHandler: (@Sendable (LocalHTTPServerState) -> Void)?
    private var generation = 0
    private var activeConnections = 0

    init(
        port: UInt16 = AppConfiguration.defaultServerPort,
        retryDelay: TimeInterval = LocalHTTPServer.defaultRetryDelay,
        idleTimeout: TimeInterval = LocalHTTPServer.defaultIdleTimeout
    ) {
        configuredPort = port
        self.retryDelay = retryDelay
        self.idleTimeout = idleTimeout
    }

    var port: UInt16 {
        lock.withLock { boundPort ?? configuredPort }
    }

    var state: LocalHTTPServerState {
        lock.withLock { currentState }
    }

    var listenEndpoint: NWEndpoint? {
        lock.withLock { listener?.parameters.requiredLocalEndpoint }
    }

    var activeConnectionCount: Int {
        queue.sync { activeConnections }
    }

    var isRunning: Bool {
        state == .running
    }

    var onEvent: (@Sendable (AgentSource, Data) -> Void)? {
        get { lock.withLock { eventHandler } }
        set { lock.withLock { eventHandler = newValue } }
    }

    var onStateChange: (@Sendable (LocalHTTPServerState) -> Void)? {
        get { lock.withLock { stateHandler } }
        set { lock.withLock { stateHandler = newValue } }
    }

    func start() throws {
        let alreadyStarted = lock.withLock { listener != nil || currentState == .starting }
        guard !alreadyStarted else {
            return
        }
        guard NWEndpoint.Port(rawValue: configuredPort) != nil else {
            throw LocalHTTPServerError.invalidPort
        }
        let token = lock.withLock {
            generation += 1
            return generation
        }
        setState(.starting, token: token)
        try launchListener(token: token, remainingRetries: 1)
    }

    func stop() {
        let (oldListener, changed) = lock.withLock { () -> (NWListener?, Bool) in
            generation += 1
            let previous = listener
            listener = nil
            boundPort = nil
            let changed = currentState != .stopped
            currentState = .stopped
            return (previous, changed)
        }
        oldListener?.cancel()
        if changed {
            notify(.stopped)
        }
    }

    private func launchListener(token: Int, remainingRetries: Int) throws {
        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true
        parameters.requiredLocalEndpoint = NWEndpoint.hostPort(
            host: NWEndpoint.Host(Self.loopbackHost),
            port: NWEndpoint.Port(rawValue: configuredPort) ?? .any
        )

        let newListener: NWListener
        do {
            newListener = try NWListener(using: parameters)
        } catch {
            setState(.failed(error.localizedDescription), token: token)
            throw LocalHTTPServerError.failedToStart(error.localizedDescription)
        }

        newListener.newConnectionHandler = { [weak self] connection in
            self?.accept(connection)
        }
        newListener.stateUpdateHandler = { [weak self, weak newListener] state in
            guard let self, let newListener else { return }
            self.handleListenerState(state, listener: newListener, token: token, remainingRetries: remainingRetries)
        }

        let installed = lock.withLock { () -> Bool in
            guard generation == token else { return false }
            listener = newListener
            return true
        }
        guard installed else {
            return
        }
        newListener.start(queue: queue)
    }

    private func handleListenerState(_ state: NWListener.State, listener: NWListener, token: Int, remainingRetries: Int) {
        switch state {
        case .ready:
            lock.withLock { boundPort = listener.port?.rawValue }
            setState(.running, token: token)
            Logger.info("Servidor local escutando em \(Self.loopbackHost):\(self.port)")
        case .failed(let error):
            listener.cancel()
            let isCurrent = lock.withLock { () -> Bool in
                guard generation == token else { return false }
                self.listener = nil
                return true
            }
            guard isCurrent else { return }
            Logger.error("Servidor local falhou: \(error.localizedDescription)")
            if remainingRetries > 0 {
                queue.asyncAfter(deadline: .now() + retryDelay) { [weak self] in
                    guard let self, self.lock.withLock({ self.generation == token }) else { return }
                    do {
                        try self.launchListener(token: token, remainingRetries: remainingRetries - 1)
                    } catch {
                        Logger.error("Nova tentativa do servidor local falhou: \(error.localizedDescription)")
                    }
                }
            } else {
                setState(.failed(error.localizedDescription), token: token)
            }
        default:
            break
        }
    }

    private func setState(_ state: LocalHTTPServerState, token: Int) {
        let changed = lock.withLock { () -> Bool in
            guard generation == token, currentState != state else { return false }
            currentState = state
            return true
        }
        if changed {
            notify(state)
        }
    }

    private func notify(_ state: LocalHTTPServerState) {
        onStateChange?(state)
    }

    private func accept(_ connection: NWConnection) {
        guard activeConnections < Self.maxConnections else {
            connection.start(queue: queue)
            ConnectionHandler.reject(connection, status: 503)
            return
        }
        activeConnections += 1
        let handler = ConnectionHandler(connection: connection, server: self, queue: queue)
        handler.start()
    }

    fileprivate func connectionFinished() {
        activeConnections -= 1
    }

    fileprivate func route(_ request: HTTPRequest) -> (status: Int, body: String) {
        do {
            switch try RequestValidator.validate(request, port: port) {
            case .health:
                return (200, #"{"ok":true,"service":"starkbar"}"#)
            case .hook(let validated):
                onEvent?(validated.source, validated.body)
                return (200, "")
            }
        } catch let error as RequestValidationError {
            if error != .unsupportedPath {
                Logger.warning("Requisição rejeitada pelo validador local (\(error)).")
            }
            return (error.status, #"{"ok":false}"#)
        } catch {
            return (400, #"{"ok":false}"#)
        }
    }
}

private final class ConnectionHandler: @unchecked Sendable {
    private let connection: NWConnection
    private let server: LocalHTTPServer
    private let queue: DispatchQueue
    private var buffer = Data()
    private var deadlineTimer: DispatchWorkItem?
    private var finished = false

    init(connection: NWConnection, server: LocalHTTPServer, queue: DispatchQueue) {
        self.connection = connection
        self.server = server
        self.queue = queue
    }

    static func reject(_ connection: NWConnection, status: Int) {
        send(connection, status: status, body: #"{"ok":false}"#) {
            connection.cancel()
        }
    }

    func start() {
        connection.start(queue: queue)
        armDeadlineTimer()
        receive()
    }

    private func receive() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { [self] data, _, isComplete, error in
            guard !finished else { return }

            if let error {
                Logger.error("Falha ao ler conexão local: \(error.localizedDescription)")
                finish()
                return
            }

            if let data, !data.isEmpty {
                buffer.append(data)
            }

            if buffer.count > HTTPRequest.maxHeaderBytes + RequestValidator.maxBodyBytes + 4 {
                respond(status: 413, body: #"{"ok":false}"#)
                return
            }

            switch HTTPRequest.parse(buffer) {
            case .request(let request):
                let result = server.route(request)
                respond(status: result.status, body: result.body)
            case .failure(let failure):
                respond(status: failure.status, body: #"{"ok":false}"#)
            case .incomplete:
                if isComplete {
                    respond(status: 400, body: #"{"ok":false}"#)
                } else {
                    receive()
                }
            }
        }
    }

    private func armDeadlineTimer() {
        deadlineTimer?.cancel()
        let timer = DispatchWorkItem { [self] in
            guard !finished else { return }
            Logger.warning("Conexão local encerrada por exceder o prazo.")
            respond(status: 408, body: #"{"ok":false}"#)
        }
        deadlineTimer = timer
        queue.asyncAfter(deadline: .now() + server.idleTimeout, execute: timer)
    }

    private func respond(status: Int, body: String) {
        guard !finished else { return }
        finished = true
        deadlineTimer?.cancel()
        Self.send(connection, status: status, body: body) { [self] in
            connection.cancel()
            server.connectionFinished()
        }
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        deadlineTimer?.cancel()
        connection.cancel()
        server.connectionFinished()
    }

    private static func send(_ connection: NWConnection, status: Int, body: String, completion: @escaping @Sendable () -> Void) {
        let payload = Data(body.utf8)
        let header = [
            "HTTP/1.1 \(status) \(reasonPhrase(for: status))",
            "Content-Type: application/json",
            "Content-Length: \(payload.count)",
            "Connection: close",
            "",
            ""
        ].joined(separator: "\r\n")
        connection.send(content: Data(header.utf8) + payload, completion: .contentProcessed { _ in
            completion()
        })
    }

    private static func reasonPhrase(for status: Int) -> String {
        switch status {
        case 200: return "OK"
        case 400: return "Bad Request"
        case 403: return "Forbidden"
        case 404: return "Not Found"
        case 405: return "Method Not Allowed"
        case 408: return "Request Timeout"
        case 411: return "Length Required"
        case 413: return "Payload Too Large"
        case 415: return "Unsupported Media Type"
        case 431: return "Request Header Fields Too Large"
        case 503: return "Service Unavailable"
        default: return "Error"
        }
    }
}
