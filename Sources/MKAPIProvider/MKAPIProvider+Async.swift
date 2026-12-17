import Moya
import Foundation

public extension MKAPIProvider {
    /// 发起支持 Swift 结构化并发取消传播的异步请求。
    ///
    /// 调用方取消当前 `Task` 时，底层 Moya `Cancellable` 会同时取消，方法会抛出
    /// `CancellationError`。请求成功、失败以及取消并发发生时，continuation 均只会恢复一次。
    ///
    /// - Parameters:
    ///   - type: 完整响应类型。
    ///   - target: 请求 API。
    ///   - callbackQueue: Moya 完成回调队列。
    ///   - progress: Moya 请求进度回调。
    /// - Returns: 解析后的响应模型。
    /// - Throws: Moya 请求错误或 `CancellationError`。
    func asyncRequest<T: MKAPIResponse>(
        _ type: T.Type,
        target: Target,
        callbackQueue: DispatchQueue? = .none,
        progress: ProgressBlock? = .none
    ) async throws -> T {
        let requestState = MKAsyncRequestState<T>()
        return try await withTaskCancellationHandler(operation: {
            try _Concurrency.Task<Never, Never>.checkCancellation()

            let response = try await withCheckedThrowingContinuation {
                (continuation: CheckedContinuation<T, Error>) in
                guard requestState.register(continuation) else { return }

                let cancellable = self.request(type,
                                               target: target,
                                               callbackQueue: callbackQueue,
                                               progress: progress) { result in
                    requestState.finish(with: result)
                }
                requestState.bind(cancellable)
            }

            // 处理请求完成与 Task.cancel() 几乎同时发生的竞态。
            try _Concurrency.Task<Never, Never>.checkCancellation()
            return response
        }, onCancel: {
            requestState.cancel()
        })
    }

}

private nonisolated final class MKAsyncRequestState<Value>: @unchecked Sendable {
    /// 当前异步请求使用的 continuation 类型。
    typealias MKContinuation = CheckedContinuation<Value, Error>

    /// 请求从创建到结束的完整状态。
    private enum MKState {
        /// 尚未注册 continuation。
        case idle
        /// continuation 已注册，Moya Cancellable 尚未返回。
        case awaitingRequest(MKContinuation)
        /// continuation 与 Moya Cancellable 均已注册。
        case running(MKContinuation, Cancellable)
        /// Swift Task 已取消；后续返回的 Moya Cancellable 也必须立即取消。
        case cancelled
        /// 请求已经完成，continuation 已恢复。
        case finished
    }

    /// 保护 `state` 的互斥锁。
    private let lock = NSLock()

    /// 当前请求状态，只能在持有 `lock` 时读写。
    private var state: MKState = .idle

    /// 注册 continuation。
    ///
    /// - Returns: `true` 表示可以启动 Moya 请求；`false` 表示 Task 已提前取消。
    func register(_ continuation: MKContinuation) -> Bool {
        let shouldStartRequest: Bool
        let shouldResumeCancellation: Bool

        lock.lock()
        switch state {
        case .idle:
            state = .awaitingRequest(continuation)
            shouldStartRequest = true
            shouldResumeCancellation = false
        case .cancelled:
            shouldStartRequest = false
            shouldResumeCancellation = true
        case .awaitingRequest, .running, .finished:
            shouldStartRequest = false
            shouldResumeCancellation = true
            assertionFailure("A continuation can only be registered once.")
        }
        lock.unlock()

        if shouldResumeCancellation {
            continuation.resume(throwing: CancellationError())
        }
        return shouldStartRequest
    }

    /// 绑定 Moya 返回的 Cancellable。
    ///
    /// 如果 Task 在 Cancellable 返回前已经取消，此方法会立即取消底层请求。
    func bind(_ cancellable: Cancellable) {
        let shouldCancel: Bool

        lock.lock()
        switch state {
        case .awaitingRequest(let continuation):
            state = .running(continuation, cancellable)
            shouldCancel = false
        case .cancelled:
            shouldCancel = true
        case .finished:
            // Moya 的 stub 可能在 request 返回 Cancellable 前同步完成。
            shouldCancel = false
        case .idle, .running:
            shouldCancel = true
            assertionFailure("A Cancellable can only be bound once.")
        }
        lock.unlock()

        if shouldCancel {
            cancellable.cancel()
        }
    }

    /// 使用 Moya 的请求结果结束异步任务。
    ///
    /// Task 已取消或请求已经结束时会忽略迟到的回调，避免重复恢复 continuation。
    func finish(with result: sending Result<Value, Error>) {
        let continuation: MKContinuation?

        lock.lock()
        switch state {
        case .awaitingRequest(let currentContinuation),
                .running(let currentContinuation, _):
            state = .finished
            continuation = currentContinuation
        case .cancelled, .finished:
            continuation = nil
        case .idle:
            continuation = nil
            assertionFailure("A request cannot finish before its continuation is registered.")
        }
        lock.unlock()

        continuation?.resume(with: result)
    }

    /// 取消 Swift Task 对应的底层 Moya 请求，并以 `CancellationError` 恢复 continuation。
    func cancel() {
        let continuation: MKContinuation?
        let cancellable: Cancellable?

        lock.lock()
        switch state {
        case .idle:
            state = .cancelled
            continuation = nil
            cancellable = nil
        case .awaitingRequest(let currentContinuation):
            state = .cancelled
            continuation = currentContinuation
            cancellable = nil
        case .running(let currentContinuation, let currentCancellable):
            state = .cancelled
            continuation = currentContinuation
            cancellable = currentCancellable
        case .cancelled, .finished:
            continuation = nil
            cancellable = nil
        }
        lock.unlock()

        // 不能在持有状态锁时调用外部取消逻辑，避免同步回调造成重入死锁。
        cancellable?.cancel()
        continuation?.resume(throwing: CancellationError())
    }
}
