import Foundation
import Moya
import Alamofire

/// 由业务模型定义成功条件。message 原样透传，允许空字符串。
public protocol MKResponseProviding {
    var code: Int { get }
    var message: String { get }
    var isSuccess: Bool { get }
}

/// 请求失败的技术原因。业务失败单独使用 serverFailed。
public enum MKRequestFailureReason: Equatable, Sendable {
    case offline
    case timedOut
    case cancelled
    case httpStatus(Int)
    case decoding
    case other
}

public typealias MKResponseCompletedBlock = (_ completed: MKResponseStatus) -> Void
public typealias MKResponseValueCompletedBlock<Value> = (_ completed: MKResponseValueStatus<Value>) -> Void

public enum MKResponseStatus: Equatable {
    case success
    case serverFailed(code: Int, message: String)
    /// statusCode 是原始 HTTP 状态码，解码失败时也可能为 200。
    case requestFailed(error: Error, reason: MKRequestFailureReason, statusCode: Int?)

    public init<T: MKResponseProviding>(response: T) {
        self = response.isSuccess ? .success : .serverFailed(code: response.code, message: response.message)
    }

    public init(error: Error, statusCode: Int? = nil) {
        let moya = error as? MoyaError
        let cause: Error
        if case let .underlying(wrapped, _) = moya {
            cause = wrapped
        } else {
            cause = error
        }
        let af = cause as? AFError
        let code = statusCode ?? moya?.response?.statusCode ?? af?.responseCode
        let underlying = af?.underlyingError ?? cause
        let reason = Self.classify(underlying, statusCode: code, cancelled: af?.isExplicitlyCancelledError == true)
        self = .requestFailed(error: error, reason: reason, statusCode: code)
    }

    private static func classify(_ error: Error, statusCode: Int?, cancelled: Bool) -> MKRequestFailureReason {
        let nsError = error as NSError
        if cancelled || error is CancellationError { return .cancelled }
        if nsError.domain == NSURLErrorDomain {
            switch nsError.code {
            case NSURLErrorCancelled: return .cancelled
            case NSURLErrorNotConnectedToInternet: return .offline
            case NSURLErrorTimedOut: return .timedOut
            default: break
            }
        }
        if let statusCode, !(200...299).contains(statusCode) { return .httpStatus(statusCode) }
        if error is DecodingError { return .decoding }
        switch error as? MoyaError {
        case .objectMapping, .jsonMapping, .stringMapping, .imageMapping: return .decoding
        default: return .other
        }
    }

    public init<T: MKResponseProviding>(result: Result<T, Error>) {
        switch result {
        case .success(let response): self.init(response: response)
        case .failure(let error): self.init(error: error)
        }
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        switch (lhs, rhs) {
        case (.success, .success): return true
        case let (.serverFailed(a, b), .serverFailed(c, d)): return a == c && b == d
        case let (.requestFailed(le, lr, lc), .requestFailed(re, rr, rc)):
            let left = le as NSError
            let right = re as NSError
            return lr == rr && lc == rc && left.domain == right.domain && left.code == right.code
        default: return false
        }
    }
}

/// 与 MKResponseStatus 共用判断逻辑。相等性只比较状态，不比较成功时的值。
public enum MKResponseValueStatus<Value>: Equatable {
    case success(value: Value?)
    case serverFailed(code: Int, message: String)
    case requestFailed(error: Error, reason: MKRequestFailureReason, statusCode: Int?)

    public init<T: MKResponseProviding>(response: T, value: Value? = nil) {
        self.init(status: MKResponseStatus(response: response), value: value)
    }

    public init(error: Error, statusCode: Int? = nil) {
        self.init(status: MKResponseStatus(error: error, statusCode: statusCode), value: nil)
    }

    private init(status: MKResponseStatus, value: Value?) {
        switch status {
        case .success: self = .success(value: value)
        case let .serverFailed(code, message): self = .serverFailed(code: code, message: message)
        case let .requestFailed(error, reason, code):
            self = .requestFailed(error: error, reason: reason, statusCode: code)
        }
    }

    public var status: MKResponseStatus {
        switch self {
        case .success: return .success
        case let .serverFailed(code, message): return .serverFailed(code: code, message: message)
        case let .requestFailed(error, reason, code):
            return .requestFailed(error: error, reason: reason, statusCode: code)
        }
    }

    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.status == rhs.status }
}
