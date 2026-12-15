module SettingHelpers
  def set_setting(key, value)
    Setting[key] = value
  end
end

RSpec.configure do |config|
  config.include SettingHelpers
end
