Pod::Spec.new do |s|
  s.name = 'MKAPIProvider'
  s.version = '1.0.0'
  s.summary = '基于 Moya 的泛型响应解码、异步请求和业务状态转换。'
  s.homepage = 'https://github.com/Fushanshui-j/MKAPIProvider'
  s.author = 'Fushanshui'
  s.license = { :type => 'Proprietary', :file => 'LICENSE' }
  s.source = { :git => 'https://github.com/Fushanshui-j/MKAPIProvider.git', :tag => s.version.to_s }
  s.ios.deployment_target = '16.0'
  s.swift_version = '6.0'
  s.source_files = 'Sources/MKAPIProvider/*.swift'
  s.dependency 'Alamofire', '~> 5.0'
  s.dependency 'Moya/Combine', '~> 15.0'
  s.dependency 'RxSwift', '~> 6.0'
end
