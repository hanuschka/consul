require "capybara/selenium/driver"

module ChromeStorageReset
  private

    def uniform_storage_clear?
      false
    end

    def execute_cdp(cmd, params = {})
      server = Capybara.current_session.server

      if cmd == "Storage.clearDataForOrigin" && params[:origin] == "*" && server
        params = params.merge(origin: server.base_url)
      end

      super(cmd, params)
    end
end

Capybara::Selenium::Driver::ChromeDriver.prepend(ChromeStorageReset)
