require_relative "../../lib/webdriver_script_adapter/ferrum_compat"

module WebDriverScriptAdapter
  describe FerrumCompat do
    describe ".cuprite?" do
      it "is true for Cuprite and Ferrum objects" do
        %w[Capybara::Cuprite::Driver Capybara::Cuprite::Browser Ferrum::Browser Ferrum::Frame].each do |name|
          expect(described_class.cuprite?(double(class: double(name:)))).to be true
        end
      end

      it "is false for Selenium" do
        expect(described_class.cuprite?(double(class: double(name: "Selenium::WebDriver::Driver")))).to be false
      end
    end

    describe ".script_target" do
      it "returns a Ferrum frame as it is" do
        frame = double("frame", class: double(name: "Ferrum::Frame"))
        expect(described_class.script_target(frame)).to be frame
      end

      it "returns the current frame of a Cuprite 1.0 driver" do
        frame = double("frame")
        expect(described_class.script_target(double("driver", current_frame: frame))).to be frame
      end

      it "returns the browser of a driver without a current frame" do
        browser = double("browser")
        expect(described_class.script_target(double("driver", browser:))).to be browser
      end

      it "unwraps a Capybara session" do
        frame = double("frame")
        session = double("session", driver: double("driver", current_frame: frame))
        expect(described_class.script_target(session)).to be frame
      end

      it "keeps a Selenium-style driver whose browser is a symbol" do
        driver = double("driver", browser: :chrome)
        expect(described_class.script_target(driver)).to be driver
      end
    end

    describe ".evaluate_func" do
      it "uses evaluate_func when the target still has it" do
        target = double("target", evaluate_func: :old)
        expect(described_class.evaluate_func(target, "(function(arg_0) { foo })", 1)).to eq :old
        expect(target).to have_received(:evaluate_func).with("(function(arg_0) { foo })", 1)
      end

      it "calls evaluate with the unwrapped declaration otherwise" do
        target = double("target", evaluate: :new)
        expect(described_class.evaluate_func(target, "(function(arg_0) { foo })", 1)).to eq :new
        expect(target).to have_received(:evaluate).with("function(arg_0) { foo }", 1)
      end
    end

    describe ".evaluate_async" do
      it "uses evaluate_async when the target still has it" do
        target = double("target", evaluate_async: :old)
        expect(described_class.evaluate_async(target, "cb()", 2, 1)).to eq :old
        expect(target).to have_received(:evaluate_async).with("cb()", 2, 1)
      end

      it "calls evaluate with the async declaration and the wait as timeout otherwise" do
        target = double("target", evaluate: :new)
        expect(described_class.evaluate_async(target, "cb()", 2, 1)).to eq :new
        expect(target).to have_received(:evaluate).with(described_class.async_declaration("cb()"), 1, timeout: 2)
      end
    end

    describe ".declaration" do
      it "strips the wrapping parentheses" do
        expect(described_class.declaration(" (function(a) { return a })\n")).to eq "function(a) { return a }"
      end

      it "leaves a bare declaration alone" do
        expect(described_class.declaration("function(a) { return a }")).to eq "function(a) { return a }"
      end
    end

    describe ".async_declaration" do
      it "passes the arguments followed by a resolver to the script" do
        script = described_class.async_declaration("const cb = arguments[arguments.length - 1]; cb(arguments[0]);")
        expect(script).to start_with("function() {")
        expect(script).to include("args.concat([resolve])")
        expect(script).to include("const cb = arguments[arguments.length - 1]; cb(arguments[0]);")
      end
    end

    context "with Ferrum 1.0's script parser" do
      before do
        require "ferrum"
        skip "needs Ferrum 1.0" unless defined?(::Ferrum::Frame::Script)
      end

      it "treats the unwrapped declaration as a function declaration" do
        script = ::Ferrum::Frame::Script.new(described_class.declaration("(function(arg_0) { return arg_0; })"))
        expect(script).to be_declaration
      end

      it "treats the async declaration as a function declaration" do
        script = ::Ferrum::Frame::Script.new(described_class.async_declaration("arguments[arguments.length - 1](1);"))
        expect(script).to be_declaration
      end
    end
  end
end
