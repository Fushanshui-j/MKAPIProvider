# MKAPIProvider

基于 Moya 的 Swift 网络请求组件。每次请求传入**完整响应类型**，同一个 Provider 就能处理列表、详情和不同格式的业务响应。回调、async/await、Combine、RxSwift 共用一套 HTTP 状态检查和解码逻辑。

[安装](#安装) · [快速开始](#快速开始) · [四种调用方式](#四种调用方式) · [响应适配](#响应适配) · [状态与错误](#状态与错误) · [插件和日志](#插件和日志) · [常见问题](#常见问题)

## 安装

支持 iOS 16 及以上。Package.swift 使用 Swift tools 6.2，组件使用 Swift 6 语言模式。依赖 Moya、Alamofire、CombineMoya 和 RxSwift。

### Swift Package Manager

在 Xcode 的 **File → Add Package Dependencies** 中输入 `https://github.com/Fushanshui-j/MKAPIProvider.git`，Dependency Rule 选择 **Branch**，填写 `master`。将唯一的产品 `MKAPIProvider` 加入 App Target。

手写 Package.swift 时，将以下声明分别放进包的 dependencies 和目标的 dependencies。

```swift
.package(url: "https://github.com/Fushanshui-j/MKAPIProvider.git", branch: "master")
```

```swift
.product(name: "MKAPIProvider", package: "MKAPIProvider")
```

### CocoaPods

在 Podfile 的应用 target 内添加以下依赖，执行 `pod install` 后打开 .xcworkspace。

```ruby
pod 'MKAPIProvider', :git => 'https://github.com/Fushanshui-j/MKAPIProvider.git', :branch => 'master'
```

本地开发可以改用 `pod 'MKAPIProvider', :path => '../MKAPIProvider'`。每个 target 只选一种方式引入同一套网络依赖，避免重复链接。

### 导入

四种调用方式都通过 `import MKAPIProvider` 获得组件扩展。文件中直接声明 `TargetType`、`AnyCancellable`、`Single` 等类型时，分别导入 Moya、Combine、RxSwift。SwiftPM 用户应在使用这些类型的目标中声明对应产品依赖。

## 第一次运行 · 不连接服务器

1. 将 [MKExample.swift](Example/MKExample.swift) 添加到 App Target，按上文准备依赖。它是示例源码文件，无需配置服务器或 Token。
2. 在测试页面的 SwiftUI `body` 中放入下面的按钮。点击一次，在 Xcode 控制台观察四种请求结果。

```swift
Button("运行网络示例") {
    _Concurrency.Task {
        do {
            try await mkExample()
        } catch {
            print(error)
        }
    }
}
```

这里显式使用 `_Concurrency.Task`，避免与 Moya.Task 重名。示例的回调和 RxSwift 打印业务状态，async/await 打印包含 Ada 的成功值，Combine 打印完整响应和完成事件。无需依赖控制台的输出顺序。

3. 把示例 `sampleData` 中的 code 从 200 改为 403，保留其他字段。再次运行，观察业务状态变为 serverFailed，同时 Combine 仍能收到模型。
4. 将 code 改回 200，再把 data 从字符串数组改成数字。此时解码会抛错，示例中的 `try await` 会提前退出，后面的 Combine 与 RxSwift 语句不会继续执行。测试完成后恢复原始 JSON。

## 快速开始

下面的示例使用本地桩数据，可以在没有后端的情况下验证解码。完整代码见 [MKExample.swift](Example/MKExample.swift)，复制到示例工程后，在异步上下文中执行 `try await mkExample()`。

假设接口返回以下 JSON。

```json
{"code":200,"message":"ok","data":["Ada"]}
```

先定义响应模型和请求目标。这里的 `Value` 对应业务字段 `data`，`MKExampleResponse<Value>` 对应整个 JSON 对象。

```swift
import Foundation
import Moya
import MKAPIProvider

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
    var sampleData: Data {
        Data(#"{"code":200,"message":"ok","data":["Ada"]}"#.utf8)
    }
}
```

再把下面的方法放到同一文件中。调用 `try await loadNames()` 应得到 `["Ada"]`。

```swift
func loadNames() async throws -> [String] {
    let provider = MKAPIProvider<MKExampleAPI>(stubClosure: MoyaProvider.immediatelyStub)
    let response = try await provider.asyncRequest(
        MKExampleResponse<[String]>.self,
        target: .names
    )
    guard response.mkIsSuccess else {
        throw NSError(domain: "Example", code: response.code,
                      userInfo: [NSLocalizedDescriptionKey: response.message])
    }
    return response.data ?? []
}
```

切换到真实服务时，替换 baseURL、路径和参数，并使用 `MKAPIProvider<MKExampleAPI>()`。保留 `immediatelyStub` 会一直返回 sampleData。

## 四种调用方式

以下片段共用这两个声明。实际应用可将 provider 保存为服务或 ViewModel 的属性。

```swift
let provider = MKAPIProvider<MKExampleAPI>(stubClosure: MoyaProvider.immediatelyStub)
let type = MKExampleResponse<[String]>.self
```

| 入口 | 返回值 | 取消方式 |
| --- | --- | --- |
| `request(_:target:callbackQueue:progress:completion:)` | Moya.Cancellable | 调用 cancel() |
| `asyncRequest(_:target:callbackQueue:progress:)` | 完整响应，失败时抛错 | 取消调用它的 Task |
| `requestPublisher(_:target:callbackQueue:)` | AnyPublisher<Response, MoyaError> | 取消订阅或释放 AnyCancellable |
| `Single<Moya.Response>.mkMapModel(_:)` | Single<Response> | 释放订阅，底层取消取决于上游 |

### 回调

```swift
let request = provider.request(type, target: .names, callbackQueue: .main) { result in
    switch result {
    case .success(let response):
        if response.mkIsSuccess {
            print(response.data ?? [])
        } else {
            print(response.message)
        }
    case .failure(let error):
        print(error.localizedDescription)
    }
}
```

需要进度时可在 completion 前传入 `progress: { print($0.progress) }`。只关心成功或失败时，可用 `MKResponseStatus(result: result)` 一次完成转换。

### async/await

```swift
do {
    let response = try await provider.asyncRequest(type, target: .names)
    print(MKResponseStatus(response: response))
} catch is CancellationError {
    // 页面离开后取消，无需展示网络错误
} catch {
    print(MKResponseStatus(error: error).failureMessage ?? "")
}
```

取消 Swift Task 时，组件会尝试取消底层 Moya 请求。callbackQueue 控制 Moya 回调队列。异步方法返回后仍遵守调用方的 actor 隔离规则。

### Combine

```swift
import Combine

var subscriptions = Set<AnyCancellable>()
provider.requestPublisher(type, target: .names)
    .receive(on: DispatchQueue.main)
    .sink(receiveCompletion: { completion in
        if case .failure(let error) = completion {
            print(error.localizedDescription)
        }
    }, receiveValue: { response in
        if response.mkIsSuccess { print(response.data ?? []) }
    })
    .store(in: &subscriptions)
```

将 subscriptions 保存为页面或 ViewModel 的属性。真实请求尚未完成就释放订阅，会导致收不到结果。闭包中访问持有订阅的对象时，注意使用弱引用。

### RxSwift

`mkMapModel` 扩展作用于已有的 `Single<Moya.Response>`。下面用本地响应演示，不需要 RxMoya。

```swift
import RxSwift

let bag = DisposeBag()
Single.just(Moya.Response(statusCode: 200, data: MKExampleAPI.names.sampleData))
    .mkMapModel(type)
    .observe(on: MainScheduler.instance)
    .subscribe(onSuccess: { response in
        print(MKResponseStatus(response: response))
    }, onFailure: { error in
        print(error.localizedDescription)
    })
    .disposed(by: bag)
```

如需用 `provider.rx.request(.names)` 替换 `Single.just(...)`，SwiftPM 还需添加 Moya 包的 RxMoya 产品并导入 RxMoya，CocoaPods 需添加 `pod 'Moya/RxSwift'`。让 DisposeBag 的生命周期覆盖整个请求。

## 响应适配

| 协议 | 何时使用 | 默认行为 |
| --- | --- | --- |
| MKAPIResponse | 所有泛型请求的完整响应模型 | 使用 JSONDecoder 解码，支持自定义 mkDecode |
| MKResponseProviding | 需要统一判断业务成功或转换状态时 | 读取 code 和 message，code 为 200 时成功 |

### 接口以 0 表示成功，字段名为 status、msg、result

```swift
struct MKResult<Value: Decodable>: MKAPIResponse, MKResponseProviding {
    let status: Int
    let msg: String?
    let result: Value?

    var code: Int { status }
    var message: String { msg ?? "" }
    var mkIsSuccess: Bool { status == 0 }
}
```

请求时传入 `MKResult<[String]>.self`，从 `response.result` 取值。若接口直接返回一个对象且没有业务码，只遵守 MKAPIResponse 即可。

### 自定义解码

```swift
struct MKProfile: MKAPIResponse {
    let userName: String

    static func mkDecode(_ data: Data) throws -> sending Self {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(Self.self, from: data)
    }
}
```

已有项目若提供 `APIResponse<T>.decode(_:)`，可通过以下扩展显式转发。只声明协议遵循会使用默认解码逻辑。保持 `sending Self` 签名，返回可安全转移的新值。

```swift
extension APIResponse: MKAPIResponse, MKResponseProviding {
    static func mkDecode(_ data: Data) throws -> sending Self {
        decode(data)
    }
}
```

已有业务代码可以用 `typealias APIProvider = MKAPIProvider` 保留原类型名。动态字段可由项目自行引入 AnyCodable，传入 `APIResponse<AnyCodable>.self`。

## 状态与错误

先检查 HTTP，再解码，最后由调用方判断业务状态。下表假设使用默认 JSONDecoder 和默认成功码。

| 实际响应 | 请求结果 | 状态转换 |
| --- | --- | --- |
| 无网络、超时 | 失败 | requestFailed |
| HTTP 401 或 500 | 失败，跳过模型解码 | requestFailed，可读取 statusCode |
| HTTP 200，字段类型错误 | MoyaError.objectMapping | requestFailed |
| HTTP 200，业务 code 为 401 | 正常返回响应 | serverFailed |
| HTTP 200，code 为 200，data 为 null 且模型允许空值 | 正常返回响应 | success，页面自行判断空状态 |

HTTP 204 虽然通过状态检查，默认解码器仍无法解析空响应体。需要在 mkDecode 中显式处理空数据。自定义解码如果吞掉错误并返回模型，调用方会收到该模型。

```swift
let status = MKResponseStatus(response: response)
switch status {
case .success:
    print(response.data ?? [])
case .serverFailed(let code, let message):
    print(code, message)
case .requestFailed(let error, let message, let statusCode):
    print(error, message, statusCode as Any)
}
```

上例中的 response 已成功解码，因此只会进入前两个分支。处理请求失败时用 `MKResponseStatus(error:)`，或者直接转换回调中的 Result。展示错误提示可读取 `failureMessage`，成功时为 nil。

- `MKResponseCompletedBlock` 用于只回传状态的业务方法。
- `MKResponseValueCompletedBlock<Value>` 用于同时回传转换后的数据。
- `MKResponseValueStatus(response: response, value: response.data)` 在成功时携带指定值。省略 value 时为 nil。比较两个成功状态时不会比较其中的数据，使用 removeDuplicates 前请注意这一点。

## 插件和日志

通过初始化参数注入 Moya 插件。下面的插件只观察 HTTP 401，可将回调替换为项目统一的登录过期处理。

```swift
struct MKSessionPlugin: PluginType {
    let onExpired: () -> Void

    func didReceive(_ result: Result<Moya.Response, MoyaError>, target: TargetType) {
        let status: Int?
        switch result {
        case .success(let response): status = response.statusCode
        case .failure(let error): status = error.response?.statusCode
        }
        if status == 401 { onExpired() }
    }
}

var plugins: [PluginType] = [MKSessionPlugin { print("登录已过期") }]
#if DEBUG
plugins += MKAPIProvider<MKExampleAPI>.mkDefaultPlugins()
#endif
let liveProvider = MKAPIProvider<MKExampleAPI>(plugins: plugins)
```

HTTP 200 中的业务失效码应在解码后处理。涉及 UI 时切换到主线程，多个请求同时失效时由项目统一去重。详细日志默认关闭，可能输出请求头、凭据和响应内容，调试敏感接口前请先脱敏。

## 常见问题

**为什么传入完整响应类型？** JSON 的根对象是 code、message、data 组成的对象。传入 data 的类型会让解码器从根节点直接读取业务字段。分页接口可传入 `MKExampleResponse<Page<Item>>.self`，其中 Page 和 Item 由项目定义。

**为什么业务失败仍进入 receiveValue 或 onSuccess？** HTTP 和模型解码均已成功。请检查 mkIsSuccess 或使用 MKResponseStatus 进行业务判断。

**如何验证不同错误？** 修改示例 sampleData 中的 code 可模拟业务失败。将 data 改为数字可模拟类型不匹配。模拟 HTTP 401 或超时时，请自定义 Moya 的 endpointClosure，单改 JSON 中的 code 不会改变 HTTP 状态码。
