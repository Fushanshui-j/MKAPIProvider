import Foundation
import Moya

/// 表示整个响应体。项目可覆盖 mkDecode 以处理自定义字段、容错和业务通知。
public protocol MKAPIResponse: Decodable, SendableMetatype {
    static func mkDecode(_ data: Data) throws -> sending Self
}

public extension MKAPIResponse {
    static func mkDecode(_ data: Data) throws -> sending Self {
        try JSONDecoder().decode(Self.self, from: data)
    }

    /// 统一检查 HTTP 状态，映射错误保留原响应，供上层诊断。
    static func mkDecodeResponse(_ response: Moya.Response) throws -> sending Self {
        _ = try response.filterSuccessfulStatusCodes()
        do {
            return try mkDecode(response.data)
        } catch {
            throw MoyaError.objectMapping(error, response)
        }
    }
}

public typealias MKAPICompletion<Value> = (sending Result<Value, Error>) -> Void

/// 沿用 Moya 的初始化参数、插件、桩数据及原始请求接口。
open class MKAPIProvider<Target: TargetType>: MoyaProvider<Target> {
    @discardableResult
    public func request<Response: MKAPIResponse>(
        _ type: Response.Type,
        target: Target,
        callbackQueue: DispatchQueue? = nil,
        progress: ProgressBlock? = nil,
        completion: @escaping MKAPICompletion<Response>
    ) -> Cancellable {
        request(target, callbackQueue: callbackQueue, progress: progress) { result in
            do {
                let value = try Response.mkDecodeResponse(result.get())
                completion(.success(value))
            } catch {
                completion(.failure(error))
            }
        }
    }

    /// 仅建议在调试环境显式启用，避免输出凭据或用户信息。
    public static func mkDefaultPlugins() -> [PluginType] {
        let format: (Data) -> String = { data in
            if let json = try? JSONSerialization.jsonObject(with: data),
               let pretty = try? JSONSerialization.data(withJSONObject: json, options: .prettyPrinted) {
                return String(decoding: pretty, as: UTF8.self)
            }
            return String(data: data, encoding: .utf8) ?? "<binary>"
        }
        let formatter = NetworkLoggerPlugin.Configuration.Formatter(requestData: format, responseData: format)
        return [NetworkLoggerPlugin(configuration: .init(formatter: formatter, logOptions: .verbose))]
    }
}
