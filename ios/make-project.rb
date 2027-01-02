# Writes HospitalTycoon.xcodeproj. Run it again after adding files: gem install xcodeproj && ruby ios/make-project.rb
require "xcodeproj"
Dir.chdir(__dir__)
ID = "io.github.jmacailao.hospitalsim"
project = Xcodeproj::Project.new("HospitalTycoon.xcodeproj")
project.build_configurations.each do |c|
  c.build_settings.merge!("IPHONEOS_DEPLOYMENT_TARGET" => "16.0", "SWIFT_VERSION" => "5.0", "TARGETED_DEVICE_FAMILY" => "1",
    "MARKETING_VERSION" => "1.0", "CURRENT_PROJECT_VERSION" => "1", "CODE_SIGN_STYLE" => "Automatic")
end
add = lambda do |target, folder, names|
  group = project.main_group.find_subpath(folder, true)
  group.set_source_tree("<group>")
  group.path = folder
  names.each do |name|
    ref = group.new_reference(name)
    if name.end_with?(".swift") then target.add_file_references([ref])
    elsif name != "Info.plist" then target.add_resources([ref])
    end
  end
end
app = project.new_target(:application, "HospitalTycoon", :ios, "16.0")
add.(app, "App", %w[App.swift GameController.swift Files.swift bridge.js Assets.xcassets PrivacyInfo.xcprivacy Info.plist])
app.add_resources([project.main_group.new_reference("../index.html")])
app.build_configurations.each do |c|
  c.build_settings.merge!("PRODUCT_BUNDLE_IDENTIFIER" => ID, "INFOPLIST_FILE" => "App/Info.plist", "GENERATE_INFOPLIST_FILE" => "NO",
    "ASSETCATALOG_COMPILER_APPICON_NAME" => "AppIcon", "TARGETED_DEVICE_FAMILY" => "1")
end
tests = project.new_target(:unit_test_bundle, "Tests", :ios, "16.0")
add.(tests, "Tests", %w[BridgeTests.swift])
play = project.new_target(:ui_test_bundle, "UITests", :ios, "16.0")
add.(play, "UITests", %w[PlayTests.swift])
[[tests, "tests", { "TEST_HOST" => "$(BUILT_PRODUCTS_DIR)/HospitalTycoon.app/HospitalTycoon", "BUNDLE_LOADER" => "$(TEST_HOST)" }],
 [play, "uitests", { "TEST_TARGET_NAME" => "HospitalTycoon" }]].each do |t, name, more|
  t.add_dependency(app)
  t.build_configurations.each { |c| c.build_settings.merge!({ "PRODUCT_BUNDLE_IDENTIFIER" => "#{ID}.#{name}", "GENERATE_INFOPLIST_FILE" => "YES" }.merge(more)) }
end
project.save
scheme = Xcodeproj::XCScheme.new
scheme.configure_with_targets(app, tests, launch_target: true)
scheme.add_test_target(play)
scheme.save_as(project.path, "HospitalTycoon", true)
