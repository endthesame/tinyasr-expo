require 'json'
package = JSON.parse(File.read(File.join(__dir__, '..', 'package.json')))

Pod::Spec.new do |s|
  s.name = 'ExpoTinyASR'
  s.version = package['version']
  s.summary = package['description']
  s.homepage = 'https://github.com/endthesame/tinyasr-expo'
  s.license = { :type => package['license'], :file => '../LICENSE' }
  s.author = 'endthesame'
  s.source = { :git => "#{s.homepage}.git", :tag => "v#{s.version}" }
  s.platform = :ios, '16.4'
  s.static_framework = true
  s.dependency 'ExpoModulesCore'
  s.frameworks = 'AVFoundation'
  s.source_files = '*.swift'
  s.vendored_frameworks = 'Frameworks/TinyASR.xcframework'
end
