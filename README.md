# MKAPIProvider

基于 Moya 的 Swift 网络请求组件。每次请求传入**完整响应类型**，同一个 Provider 就能处理列表、详情和不同格式的业务响应。回调、async/await、Combine、RxSwift 共用一套 HTTP 状态检查和解码逻辑。

[集成](#集成) · [快速开始](#快速开始) · [四种调用方式](#四种调用方式) · [响应适配](#响应适配) · [状态与错误](#状态与错误) · [插件和日志](#插件和日志) · [常见问题](#常见问题)

## 运行完整示例

```bash
git clone https://github.com/Fushanshui-j/MKAPIProvider.git
open MKAPIProvider/Example/MKAPIProviderExample.xcodeproj
```

用支持 Swift 6.2 的 Xcode 打开[示例工程](Example/MKAPIProviderExample.xcodeproj)，选择 **MKAPIProviderExample** 和 iOS 16 或更高版本的 iPhone 模拟器，按 **⌘R**。工程直接引用仓库内的组件源码。首次解析第三方依赖时需要联网，真机运行还需选择签名团队。

[查看完整示例源码](Example/Example.swift) · 集成到已有 App 时，只需参考页面和调用逻辑，保留自己项目的 App 入口。

<img src="Docs/Example.jpg" width="280" alt="MKAPIProvider 示例在 iPhone 模拟器中的运行效果">

### 操作步骤与预期结果

启动时用 Moya 的 immediatelyStub 返回一份本地成员列表，屏幕显示 Ada。右上角「重试」会再次执行，整个过程无需服务器、账号或 Token。

| 从哪里读 | 运行时发生什么 |
| --- | --- |
| `MKExampleAPI.names` | 定义路径、请求方法和 sampleData。替换 JSON 就能复现后台的返回结构 |
| `MKExampleResponse<Value>` | 业务层用 isSuccess 判断成功，Value 决定 data 的解码目标 |
| `mkExample()` | 对同一数据分别演示回调、async/await、Combine 和 RxSwift 的 Single 映射 |
| `mkExampleFailures()` | 以固定输入验证七个错误场景，观察控制台的分类与提示文案 |
| `MKRequestDemo.run()` | 请求期间禁用重试，结束后恢复按钮。页面显示成员或失败原因 |

页面下方的离线和超时提示是主动生成的样本，和上方成功请求相互独立。真实网络请求要持有 Combine 订阅或 RxSwift 的 DisposeBag，直到请求完成或页面主动取消。

## 集成

支持 iOS 16 及以上。Package.swift 使用 Swift tools 6.2，组件使用 Swift 6 语言模式。依赖 Moya、Alamofire、CombineMoya 和 RxSwift。

### 本地验证

在 Xcode 选择 Add Package Dependencies → Add Local，选择含 Package.swift 的 MKAPIProvider 文件夹并关联同名产品。CocoaPods 可使用 `pod 'MKAPIProvider', :path => '../MKAPIProvider'`。切换前移除同一产品的另一来源。以下远端说明适用于包含本次协议变更的提交。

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

每个 target 只选一种方式引入同一套网络依赖，避免重复链接。

### 导入

四种调用方式都通过 `import MKAPIProvider` 获得组件扩展。文件中直接声明 `TargetType`、`AnyCancellable`、`Single` 等类型时，分别导入 Moya、Combine、RxSwift。SwiftPM 用户应在使用这些类型的目标中声明对应产品依赖。

## 第一次运行 · 不连接服务器

1. 运行示例工程，在 Xcode 打开调试控制台，查看请求结果和错误分类。
2. 点击右上角「重试」，观察按钮状态和请求日志。

示例会先执行 `mkExampleFailures()`，分别展示业务拒绝、空消息、离线、超时、HTTP 503、解码失败和取消。取消时打印“不显示提示”。也可以单独调用这个同步函数。

这里显式使用 `_Concurrency.Task`，避免与 Moya.Task 重名。示例的回调和 RxSwift 打印业务状态，async/await 打印包含 Ada 的成功值，Combine 打印完整响应和完成事件。无需依赖控制台的输出顺序。

3. 把示例 `sampleData` 中的 code 从 200 改为 403，保留其他字段。再次运行，观察业务状态变为 serverFailed，同时 Combine 仍能收到模型。
4. 将 code 改回 200，再把 data 从字符串数组改成数字。此时解码会抛错，示例中的 `try await` 会提前退出，后面的 Combine 与 RxSwift 语句不会继续执行。测试完成后恢复原始 JSON。

## 快速开始

下面使用本地桩数据验证解码。完整调用见 [Example.swift](Example/Example.swift) 中的 `mkExample()`。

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
    var isSuccess: Bool { code == 200 }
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
    guard response.isSuccess else {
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
        if response.isSuccess {
            print(response.data ?? [])
        } else {
            print(response.message)
        }
    case .failure(let error):
        print(MKResponseStatus(error: error))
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
    print(MKResponseStatus(error: error))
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
            print(MKResponseStatus(error: error))
        }
    }, receiveValue: { response in
        if response.isSuccess { print(response.data ?? []) }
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
        print(MKResponseStatus(error: error))
    })
    .disposed(by: bag)
```

如需用 `provider.rx.request(.names)` 替换 `Single.just(...)`，SwiftPM 还需添加 Moya 包的 RxMoya 产品并导入 RxMoya，CocoaPods 需添加 `pod 'Moya/RxSwift'`。让 DisposeBag 的生命周期覆盖整个请求。

## 响应适配

| 协议 | 何时使用 | 默认行为 |
| --- | --- | --- |
| MKAPIResponse | 所有泛型请求的完整响应模型 | 使用 JSONDecoder 解码，支持自定义 decode |
| MKResponseProviding | 需要统一判断业务成功或转换状态时 | 必须提供 code、message 和 isSuccess，成功条件由模型决定 |

### 接口以 0 表示成功，字段名为 status、msg、result

```swift
struct MKResult<Value: Decodable>: MKAPIResponse, MKResponseProviding {
    let status: Int
    let msg: String?
    let result: Value?

    var code: Int { status }
    var message: String { msg ?? "" }
    var isSuccess: Bool { status == 0 }
}
```

请求时传入 `MKResult<[String]>.self`，从 `response.result` 取值。若接口直接返回一个对象且没有业务码，只遵守 MKAPIResponse 即可。

### 自定义解码

```swift
struct MKProfile: MKAPIResponse {
    let userName: String

    static func decode(_ data: Data) throws -> sending Self {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(Self.self, from: data)
    }
}
```

已有模型如已实现相同签名的 `static func decode(_ data: Data) throws -> sending Self`，直接声明遵守 MKAPIResponse 即可。需要自定义解码时请核对方法签名，避免回落到默认 JSONDecoder。

已有业务代码可以用 `typealias APIProvider = MKAPIProvider` 保留原类型名。动态字段可由项目自行引入 AnyCodable，传入 `APIResponse<AnyCodable>.self`。

## 状态与错误

业务判断由模型的 `isSuccess` 决定。组件返回错误原因、原始 Error 和可用的 HTTP 状态码，保留业务消息原文，包括空白字符串。应用负责选择提示、图标、重试方式和本地化资源。

| 场景 | 状态或 reason | 建议处理 |
| --- | --- | --- |
| 断网 | `.offline` | 提醒检查网络 |
| 请求超时 | `.timedOut` | 提供重试 |
| 主动取消 | `.cancelled` | 通常静默结束 |
| HTTP 401、503 | `.httpStatus(401)`、`.httpStatus(503)` | 登录或服务错误 |
| HTTP 200，字段类型不匹配 | `.decoding`，statusCode 仍为 200 | 检查模型与原始数据 |
| 其他未识别错误 | `.other` | 应用兜底 |
| 解码成功但 isSuccess 为 false | `.serverFailed(code:message:)` | 按业务码处理或使用可信消息 |
| isSuccess 为 true 且 data 为空 | `.success` | 根据业务决定空态 |

`MKResponseStatus(response:)` 只处理已解码的模型。回调可使用 `MKResponseStatus(result:)`。Combine 的 receiveCompletion、async 的 catch 和 RxSwift 的 onFailure 用 `MKResponseStatus(error:)`。HTTP 204 的空响应需要自定义 decode 处理；若自行吞掉解码异常，组件只能按照返回的模型判断业务结果。

### 在应用层统一生成提示

以下函数属于示例工程。可直接在 ViewModel 中调用 `mkExampleMessage(MKResponseStatus(error: error))`，返回 nil 时不弹出提示。若服务端消息包含技术细节，请改用业务码映射。

```swift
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
```

### 从旧版迁移

- 将 `mkIsSuccess` 改为 `isSuccess`。原先依赖默认 200 的模型需要显式实现 `var isSuccess: Bool { code == 200 }`。
- 自定义 `mkDecode(_:)` 请更名为 `decode(_:)`。旧方法不会被新协议自动调用。
- `.requestFailed` 第二个关联值由 String 改为 MKRequestFailureReason。将 `failureMessage`、`mkRequestFailDesc`、`mkRequestSuccCode` 的使用迁到项目层。创建状态时无需额外配置。
- 携带数据时，可用 `mkExampleMessage(valueStatus.status)` 复用同一个提示函数。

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

**为什么业务失败仍进入 receiveValue 或 onSuccess？** HTTP 和模型解码均已成功。请检查 isSuccess 或使用 MKResponseStatus 进行业务判断。

**如何验证不同错误？** 修改示例 sampleData 中的 code 可模拟业务失败。将 data 改为数字可模拟类型不匹配。模拟 HTTP 401 或超时时，请自定义 Moya 的 endpointClosure，单改 JSON 中的 code 不会改变 HTTP 状态码。
