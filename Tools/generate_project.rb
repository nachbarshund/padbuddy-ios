# Writes PadBuddy.xcodeproj from the folders. Run after adding, moving or removing files and after changing VERSION:
#   gem install xcodeproj && ruby Tools/generate_project.rb
# The result is committed, so builds need no extra tools and Xcode Cloud finds the project.
require "xcodeproj"

ROOT = File.expand_path("..", __dir__)
VERSION = File.read(File.join(ROOT, "VERSION")).strip
BUNDLE_ID = "com.zotter.padbuddy"

path = File.join(ROOT, "PadBuddy.xcodeproj")
FileUtils.rm_rf(path)
project = Xcodeproj::Project.new(path, false, 56)
project.root_object.development_region = "de"
project.root_object.known_regions = %w[de Base]

project.build_configurations.each do |config|
  config.build_settings.merge!(
    "MARKETING_VERSION" => VERSION,
    "CURRENT_PROJECT_VERSION" => "1", # Xcode Cloud sets the real number
    "DEVELOPMENT_TEAM" => "ENA44A52PQ",
    "CODE_SIGN_STYLE" => "Automatic",
    "IPHONEOS_DEPLOYMENT_TARGET" => "17.0",
    "WATCHOS_DEPLOYMENT_TARGET" => "10.0",
    "SWIFT_VERSION" => "5.0",
    "GENERATE_INFOPLIST_FILE" => "YES",
    "INFOPLIST_KEY_CFBundleDisplayName" => "PadBuddy",
    "INFOPLIST_KEY_ITSAppUsesNonExemptEncryption" => "NO"
  )
end

app = project.new_target(:application, "PadBuddy", :ios, "17.0", nil, :swift)
watch = project.new_target(:application, "PadBuddyWatch", :watchos, "10.0", nil, :swift)
widget = project.new_target(:app_extension, "PadBuddyWidget", :ios, "17.0", nil, :swift)
tests = project.new_target(:unit_test_bundle, "PadBuddyTests", :ios, "17.0", nil, :swift)
# Swift links what it imports. The entries made here name a fixed SDK version.
[app, watch, widget, tests].each { |target| target.frameworks_build_phase.clear }
project.files.select { |file| file.path.end_with?(".framework") }.each(&:remove_from_project)
project.frameworks_group.remove_from_project

def add_folder(project, folder, targets)
  main = project.main_group.new_group(folder, folder)
  Dir.glob(File.join(ROOT, folder, "**/*")).sort.each do |file|
    next if file.include?(".xcassets/") || (File.directory?(file) && !file.end_with?(".xcassets"))
    relative = file.delete_prefix(File.join(ROOT, folder) + "/")
    group = File.dirname(relative).split("/").reject { |p| p == "." }.reduce(main) { |g, name| g[name] || g.new_group(name, name) }
    reference = group.new_file(File.basename(file))
    case File.extname(file)
    when ".swift" then targets.each { |t| t.source_build_phase.add_file_reference(reference) }
    when ".xcassets", ".xcprivacy" then targets.each { |t| t.resources_build_phase.add_file_reference(reference) }
    end
  end
end

add_folder(project, "App", [app])
add_folder(project, "Watch", [watch])
# Draws the Live Activity and the widget with today's steps.
add_folder(project, "Widget", [widget])
add_folder(project, "Activity", [app, widget])
add_folder(project, "Shared", [app, watch, widget])
add_folder(project, "Tests", [tests])
# Shown in the app under "Was ist neu".
app.resources_build_phase.add_file_reference(project.main_group.new_file("CHANGELOG.md"))

def settings(target, values)
  target.build_configurations.each { |config| config.build_settings.merge!(values) }
end

settings(app,
  "PRODUCT_BUNDLE_IDENTIFIER" => BUNDLE_ID,
  "TARGETED_DEVICE_FAMILY" => "1",
  # Only what has no build setting: Bluetooth in the background, so a walk goes on when the screen is locked.
  "INFOPLIST_FILE" => "App/Info.plist",
  "CODE_SIGN_ENTITLEMENTS" => "App/PadBuddy.entitlements",
  "INFOPLIST_KEY_NSHealthUpdateUsageDescription" => "PadBuddy speichert Deine Trainings auf dem Laufband mit Dauer, Strecke und Kalorien und ergänzt fehlende Schritte.",
  "INFOPLIST_KEY_NSHealthShareUsageDescription" => "PadBuddy prüft, ob zur selben Zeit schon ein Training oder Schritte gespeichert sind, damit nichts doppelt zählt, und zeigt Deine Schritte von heute.",
  "ASSETCATALOG_COMPILER_APPICON_NAME" => "AppIcon",
  "ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME" => "AccentColor",
  "LD_RUNPATH_SEARCH_PATHS" => ["$(inherited)", "@executable_path/Frameworks"],
  "INFOPLIST_KEY_UIApplicationSceneManifest_Generation" => "YES",
  "INFOPLIST_KEY_UILaunchScreen_Generation" => "YES",
  "INFOPLIST_KEY_NSBluetoothAlwaysUsageDescription" => "PadBuddy sucht Dein Laufband, liest seine Werte und steuert es, wenn Du es antippst.",
  "INFOPLIST_KEY_NSSupportsLiveActivities" => "YES",
  "INFOPLIST_KEY_UIUserInterfaceStyle" => "Dark",
  "INFOPLIST_KEY_LSApplicationCategoryType" => "public.app-category.healthcare-fitness",
  "INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone" => "UIInterfaceOrientationPortrait UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight")
settings(watch,
  "PRODUCT_BUNDLE_IDENTIFIER" => "#{BUNDLE_ID}.watchkitapp",
  "CODE_SIGN_ENTITLEMENTS" => "Watch/PadBuddyWatch.entitlements",
  "INFOPLIST_KEY_NSHealthShareUsageDescription" => "PadBuddy zeigt während des Trainings Deinen aktuellen Puls.",
  "INFOPLIST_KEY_NSHealthUpdateUsageDescription" => "Um den Puls laufend zu messen, startet PadBuddy auf der Watch ein Training. Gespeichert wird Dein Training nur auf dem iPhone.",
  "SDKROOT" => "watchos",
  # Only what has no simple build setting: a tap on the Live Activity opens the watch app, and measuring the pulse goes on with the wrist down.
  "INFOPLIST_FILE" => "Watch/Info.plist",
  "TARGETED_DEVICE_FAMILY" => "4",
  "ASSETCATALOG_COMPILER_APPICON_NAME" => "AppIcon",
  "ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME" => "AccentColor",
  "LD_RUNPATH_SEARCH_PATHS" => ["$(inherited)", "@executable_path/Frameworks"],
  "INFOPLIST_KEY_WKCompanionAppBundleIdentifier" => BUNDLE_ID,
  "INFOPLIST_KEY_WKApplication" => "YES",
  "SKIP_INSTALL" => "YES")
settings(widget,
  "PRODUCT_BUNDLE_IDENTIFIER" => "#{BUNDLE_ID}.widget",
  "TARGETED_DEVICE_FAMILY" => "1",
  "INFOPLIST_FILE" => "Widget/Info.plist",
  "CODE_SIGN_ENTITLEMENTS" => "Widget/PadBuddyWidget.entitlements",
  "INFOPLIST_KEY_NSHealthShareUsageDescription" => "Das Widget zeigt Deine Schritte von heute.",
  "INFOPLIST_KEY_NSHealthUpdateUsageDescription" => "Das Widget schreibt nichts in Apple Health, das macht nur die App.",
  "APPLICATION_EXTENSION_API_ONLY" => "YES",
  "LD_RUNPATH_SEARCH_PATHS" => ["$(inherited)", "@executable_path/Frameworks", "@executable_path/../../Frameworks"],
  "SKIP_INSTALL" => "YES")
settings(tests,
  "PRODUCT_BUNDLE_IDENTIFIER" => "#{BUNDLE_ID}.tests",
  "TEST_HOST" => "$(BUILT_PRODUCTS_DIR)/PadBuddy.app/PadBuddy",
  "BUNDLE_LOADER" => "$(TEST_HOST)")

app.add_dependency(watch)
embed = app.new_copy_files_build_phase("Embed Watch Content")
embed.symbol_dst_subfolder_spec = :products_directory
embed.dst_path = "$(CONTENTS_FOLDER_PATH)/Watch"
embed.add_file_reference(watch.product_reference).settings = { "ATTRIBUTES" => ["RemoveHeadersOnCopy"] }
app.add_dependency(widget)
extensions = app.new_copy_files_build_phase("Embed Foundation Extensions")
extensions.symbol_dst_subfolder_spec = :plug_ins
extensions.add_file_reference(widget.product_reference).settings = { "ATTRIBUTES" => ["RemoveHeadersOnCopy"] }
tests.add_dependency(app)

project.save

# Shared scheme, Xcode Cloud archives with it. The watch app is built and packed along with the iPhone app.
scheme = Xcodeproj::XCScheme.new
scheme.add_build_target(app)
scheme.add_test_target(tests)
scheme.set_launch_target(app)
scheme.archive_action.build_configuration = "Release"
scheme.save_as(path, "PadBuddy", true)
