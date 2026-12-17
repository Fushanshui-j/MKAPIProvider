import Foundation
import Moya
import MKAPIProvider
import Combine
import RxSwift

struct MKExampleResponse<Value: Decodable>: MKAPIResponse, MKResponseProviding {
    let code: Int
    let message: String
    let data: Value?
}

enum MKExampleAPI: TargetType {
    case names

    var baseURL: URL { URL(string: "https://example.com")! }
    var path: String { "/names" }
    var method: Moya.Method { .get }
    var task: Moya.Task { .requestPlain }
    var headers: [String: String]? { nil }
    var sampleData: Data { Data(#"{"code":200,"message":"ok","data":["Ada"]}"#.utf8) }
}

/// 使用本地桩数据，无需真实服务器。
func mkExample() async throws {
    let provider = MKAPIProvider<MKExampleAPI>(stubClosure: MoyaProvider.immediatelyStub)
    let type = MKExampleResponse<[String]>.self
    provider.request(type, target: .names) { result in
        print(MKResponseStatus(result: result))
    }
    let response = try await provider.asyncRequest(type, target: .names)
    print(MKResponseValueStatus(response: response, value: response.data))

    let subscription = provider.requestPublisher(type, target: .names)
        .sink(receiveCompletion: { print($0) }, receiveValue: { print($0) })
    let disposable = Single.just(Moya.Response(statusCode: 200, data: MKExampleAPI.names.sampleData))
        .mkMapModel(type)
        .subscribe(onSuccess: { print($0) }, onFailure: { print($0) })
    withExtendedLifetime(subscription) {}
    disposable.dispose()
}
