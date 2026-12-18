module WebDriverScriptAdapter
  # Ferrum 1.0 dropped #evaluate_func/#evaluate_async; its #evaluate calls a declaration and awaits promises.
  # Ferrum::Browser always targets the first window, so scripts run in the driver's #current_frame instead.
  module FerrumCompat
    module_function

    def cuprite?(target)
      name = target.class.name.to_s
      name.include?("Cuprite") || name.start_with?("Ferrum::")
    end

    def script_target(page)
      return page if page.class.name.to_s.start_with?("Ferrum::")

      driver = page.respond_to?(:driver) ? page.driver : page
      return driver.current_frame if driver.respond_to?(:current_frame)
      return driver.browser if driver.respond_to?(:browser) && !driver.browser.is_a?(::Symbol)

      driver
    end

    def evaluate_func(target, function, *args)
      return target.evaluate_func(function, *args) if target.respond_to?(:evaluate_func)

      target.evaluate(declaration(function), *args)
    end

    def evaluate_async(target, script, wait, *args)
      return target.evaluate_async(script, wait, *args) if target.respond_to?(:evaluate_async)

      target.evaluate(async_declaration(script), *args, timeout: wait)
    end

    def declaration(function)
      code = function.strip
      code.start_with?("(") && code.end_with?(")") ? code[1..-2].strip : code
    end

    # Passes a resolver as the last argument, matching the callback convention of #evaluate_async
    def async_declaration(script)
      <<~JS.strip
        function() {
          const args = Array.prototype.slice.call(arguments);
          return new Promise(function(resolve) {
            (function() { #{script} }).apply(null, args.concat([resolve]));
          });
        }
      JS
    end
  end
end
