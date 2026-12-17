import Foundation
import Moya
import Alamofire

public extension Int {
    static let mkRequestSuccCode = 200
}

public extension String {
    static var mkRequestFailDesc: String { "网络断开啦\n请连接后重试" }
}

/// 独立于解码协议，只有需要转换业务状态的响应才需要遵守。
public protocol MKResponseProviding {
    var code: Int { get }
    var message: String { get }
    var mkIsSuccess: Bool { get }
}

public extension MKResponseProviding {
    var mkIsSuccess: Bool { code == .mkRequestSuccCode }
}

private let mkFallbackMessage = "出了点小问题，请稍后重试～"

private extension MKResponseProviding {
    var mkFailureMessage: String {
        message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? mkFallbackMessage : message
    }
}

private func requestFailureDetails(for error: Error, statusCode: Int?) -> (message: String, statusCode: Int?) {
    let underlying: Error
    if case let MoyaError.underlying(cause, _) = error {
        underlying = cause
    } else {
        underlying = error
    }
    let code = statusCode ?? (error as? MoyaError)?.response?.statusCode
        ?? (underlying as? AFError)?.responseCode
    if let code {
        return (mkFallbackMessage, code)
    }
    let nsError = ((underlying as? AFError)?.underlyingError ?? underlying) as NSError
    let offline = nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorNotConnectedToInternet
    return (offline ? .mkRequestFailDesc : error.localizedDescription, nil)
}

public typealias MKResponseCompletedBlock = (_ completed: MKResponseStatus) -> Void
public typealias MKResponseValueCompletedBlock<Value> = (_ completed: MKResponseValueStatus<Value>) -> Void

public enum MKResponseStatus: Equatable {
    case success
    case serverFailed(code: Int, message: String)
    case requestFailed(error: Error, message: String, statusCode: Int?)

    public init<T: MKResponseProviding>(response: T) {
        if response.mkIsSuccess {
            self = .success
        } else {
            self = .serverFailed(code: response.code, message: response.mkFailureMessage)
        }
    }

    public init(error: Error, statusCode: Int? = nil) {
        let failure = requestFailureDetails(for: error, statusCode: statusCode)
        self = .requestFailed(error: error, message: failure.message, statusCode: failure.statusCode)
    }

    public init<T: MKResponseProviding>(result: Result<T, Error>) {
        switch result {
        case .success(let response):
            self.init(response: response)
        case .failure(let error):
            self.init(error: error)
        }
    }

    public var failureMessage: String? {
        switch self {
        case .success:
            return nil
        case .serverFailed(_, let message), .requestFailed(_, let message, _):
            return message
        }
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        switch (lhs, rhs) {
        case (.success, .success):
            return true
        case let (.requestFailed(lError, lMsg, lCode), .requestFailed(rError, rMsg, rCode)):
            return lError.localizedDescription == rError.localizedDescription &&
            lMsg == rMsg && lCode == rCode
        case let (.serverFailed(lCode, lMsg), .serverFailed(rCode, rMsg)):
            return lCode == rCode && lMsg == rMsg
        default:
            return false
        }
    }
}

/// 相等性只比较请求状态，不比较成功时的业务值。
public enum MKResponseValueStatus<Value>: Equatable {
    case success(value: Value?)
    case serverFailed(code: Int, message: String)
    case requestFailed(error: Error, message: String, statusCode: Int?)

    public init<T: MKResponseProviding>(response: T, value: Value? = nil) {
        if response.mkIsSuccess {
            self = .success(value: value)
        } else {
            self = .serverFailed(code: response.code, message: response.mkFailureMessage)
        }
    }

    public init(error: Error, statusCode: Int? = nil) {
        let failure = requestFailureDetails(for: error, statusCode: statusCode)
        self = .requestFailed(error: error, message: failure.message, statusCode: failure.statusCode)
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        switch (lhs, rhs) {
        case (.success, .success):
            return true
        case let (.requestFailed(lError, lMsg, lCode), .requestFailed(rError, rMsg, rCode)):
            return lError.localizedDescription == rError.localizedDescription &&
            lMsg == rMsg && lCode == rCode
        case let (.serverFailed(lCode, lMsg), .serverFailed(rCode, rMsg)):
            return lCode == rCode && lMsg == rMsg
        default:
            return false
        }
    }
}
