# Adds two UI test targets to the generated project, only for the pictures. Run in the root of the repository, never commit the result.
require "xcodeproj"
project = Xcodeproj::Project.open("PadBuddy.xcodeproj")
app, watch = %w[PadBuddy PadBuddyWatch].map { |name| project.targets.find { |t| t.name == name } }
group = project.main_group.new_group("Pictures", "Tools/pictures")
logic = %w[Shared/Walk.swift Shared/WalkMath.swift App/Data/BeltWalk.swift App/Data/ManualBelt.swift App/Data/WalkBelt.swift App/Data/BeltProtocol.swift]
[["PhonePictures", :ios, "17.0", app, "1", logic], ["WatchPictures", :watchos, "10.0", watch, "4", []]].each do |name, platform, version, host, family, extra|
  target = project.new_target(:ui_test_bundle, name, platform, version, nil, :swift)
  target.frameworks_build_phase.clear
  target.source_build_phase.add_file_reference(group.new_file("#{name}.swift"))
  extra.each { |path| target.source_build_phase.add_file_reference(project.main_group.new_file(path)) }
  target.add_dependency(host)
  target.build_configurations.each do |config|
    config.build_settings.merge!("PRODUCT_BUNDLE_IDENTIFIER" => "com.zotter.padbuddy.#{name.downcase}", "TEST_TARGET_NAME" => host.name,
                                 "TARGETED_DEVICE_FAMILY" => family, "GENERATE_INFOPLIST_FILE" => "YES")
    config.build_settings["SDKROOT"] = "watchos" if platform == :watchos
  end
  scheme = Xcodeproj::XCScheme.new
  scheme.add_build_target(host)
  scheme.add_test_target(target)
  scheme.save_as(project.path, name, true)
end
project.save
