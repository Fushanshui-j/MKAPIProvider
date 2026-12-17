import Foundation
import Moya
import MKAPIProvider
import Combine
import RxSwift
import UIKit

@main
final class MKAppDelegate: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     configurationForConnecting session: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: session.role)
        configuration.delegateClass = MKSceneDelegate.self
        return configuration
    }
}

final class MKSceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession,
               options connectionOptions: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UINavigationController(rootViewController: MKRequestDemo())
        window.tintColor = .systemIndigo
        window.makeKeyAndVisible()
        self.window = window
    }
}

// MARK: - MKAPIProvider 使用示例

struct MKExampleResponse<Value: Decodable>: MKAPIResponse, MKResponseProviding {
    let code: Int
    let message: String
    let data: Value?
    var isSuccess: Bool { code == 200 }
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

/// 应用层示例。生产项目可在此使用本地化资源，或按页面选择提示。
func mkExampleMessage(_ status: MKResponseStatus) -> String? {
    switch status {
    case .success:
        return nil
    case .serverFailed(_, let message):
        let text = message.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? "操作失败，请重试" : text
    case .requestFailed(_, let reason, _):
        switch reason {
        case .offline: return "请检查网络连接"
        case .timedOut: return "请求超时，请重试"
        case .httpStatus(401): return "请重新登录"
        case .httpStatus: return "服务暂时不可用"
        case .decoding: return "数据格式不正确"
        case .cancelled: return nil
        case .other: return "加载失败，请重试"
        }
    }
}

/// 不依赖网络，直接验证业务码、传输错误、解码错误和取消。
func mkExampleFailures() {
    let http = Moya.Response(statusCode: 503, data: Data())
    let invalid = Moya.Response(statusCode: 200, data: Data("{}".utf8))
    let samples: [MKResponseStatus] = [
        .init(response: MKExampleResponse<String>(code: 403, message: "没有访问权限", data: nil)),
        .init(response: MKExampleResponse<String>(code: 403, message: "  ", data: nil)),
        .init(error: MoyaError.underlying(URLError(.notConnectedToInternet), nil)),
        .init(error: URLError(.timedOut)),
        .init(error: MoyaError.statusCode(http)),
        .init(error: MoyaError.jsonMapping(invalid)),
        .init(error: CancellationError())
    ]
    for status in samples {
        print(status, mkExampleMessage(status) ?? "不显示提示")
    }
}

/// 使用本地桩数据，无需真实服务器。
@discardableResult
func mkExample() async throws -> [String] {
    mkExampleFailures()
    let provider = MKAPIProvider<MKExampleAPI>(stubClosure: MoyaProvider.immediatelyStub)
    let type = MKExampleResponse<[String]>.self
    provider.request(type, target: .names) { result in
        let status = MKResponseStatus(result: result)
        print(status, mkExampleMessage(status) ?? "")
    }
    let response = try await provider.asyncRequest(type, target: .names)
    print(MKResponseValueStatus(response: response, value: response.data))

    let subscription = provider.requestPublisher(type, target: .names)
        .sink(receiveCompletion: { print($0) }, receiveValue: { print($0) })
    let disposable = Single.just(Moya.Response(statusCode: 200, data: MKExampleAPI.names.sampleData))
        .mkMapModel(type)
        .subscribe(onSuccess: { print(MKResponseStatus(response: $0)) },
                   onFailure: { print(MKResponseStatus(error: $0)) })
    withExtendedLifetime(subscription) {}
    disposable.dispose()
    guard response.isSuccess else {
        throw NSError(domain: "Example.Business", code: response.code, userInfo: [
            NSLocalizedDescriptionKey: mkExampleMessage(.init(response: response)) ?? "请求未通过"
        ])
    }
    return response.data ?? []
}

@MainActor
final class MKRequestDemo: UIViewController {
    private let output = UITextView()
    override func viewDidLoad() {
        super.viewDidLoad()
        title = "离线请求"
        view.backgroundColor = .systemBackground
        output.frame = view.bounds.insetBy(dx: 16, dy: 0)
        output.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        output.isEditable = false
        output.font = .preferredFont(forTextStyle: .body)
        view.addSubview(output)
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "重试", primaryAction: UIAction { [weak self] _ in self?.run() })
        run()
    }

    private func run() {
        navigationItem.rightBarButtonItem?.isEnabled = false
        output.text = "正在读取本地数据…"
        _Concurrency.Task { [weak self] in
            defer { self?.navigationItem.rightBarButtonItem?.isEnabled = true }
            do {
                let names = try await mkExample()
                let results = [URLError(.notConnectedToInternet), URLError(.timedOut)]
                    .compactMap { mkExampleMessage(.init(error: $0)) }
                self?.output.text = (["成员列表", names.joined(separator: ", "), "", "模拟错误提示"] + results
                    + ["", "四种调用方式及分类结果见 Xcode 控制台。"]).joined(separator: "\n")
            } catch {
                self?.output.text = (error as NSError).domain == "Example.Business"
                    ? error.localizedDescription : mkExampleMessage(.init(error: error))
            }
        }
    }
}
