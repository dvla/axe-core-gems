require "spec_helper"
require_relative "../../../lib/axe/api/run"

module Axe::API
  describe Run do
    describe "@context" do
      let(:context) { spy("context") }
      before :each do
        subject.instance_variable_set :@context, context
      end

      it "should be delegated #within" do
        subject.within :foo
        expect(context).to have_received(:within).with(:foo)
      end

      it "should be delegated #excluding" do
        subject.excluding :foo
        expect(context).to have_received(:excluding).with(:foo)
      end
    end

    describe "#iframes?" do
      it "should be true when the iframes option is absent" do
        expect(subject.iframes?).to be true
      end

      it "should be true when the iframes option is true" do
        subject.with_options "iframes" => true
        expect(subject.iframes?).to be true
      end

      it "should be true when only other options are set" do
        subject.with_options "runOnly" => "label"
        expect(subject.iframes?).to be true
      end

      it "should be false when the iframes option is false with a string key" do
        subject.with_options "iframes" => false
        expect(subject.iframes?).to be false
      end

      it "should use the later value when a string key follows a symbol key" do
        subject.with_options iframes: false
        subject.with_options "iframes" => true
        expect(subject.iframes?).to be true
      end

      it "should use the later value when a symbol key follows a string key" do
        subject.with_options "iframes" => true
        subject.with_options iframes: false
        expect(subject.iframes?).to be false
      end

      it "should be false when the iframes option is false with a symbol key" do
        subject.with_options iframes: false
        expect(subject.iframes?).to be false
      end
    end

    describe "@options" do
      let(:options) { spy("options") }
      before :each do
        subject.instance_variable_set :@options, options
      end

      it "should be delegated #according_to" do
        subject.according_to :foo
        expect(options).to have_received(:according_to).with(:foo)
      end

      it "should be delegated #checking" do
        subject.checking :foo
        expect(options).to have_received(:checking).with(:foo)
      end

      it "should be delegated #checking_only" do
        subject.checking_only :foo
        expect(options).to have_received(:checking_only).with(:foo)
      end

      it "should be delegated #skipping" do
        subject.skipping :foo
        expect(options).to have_received(:skipping).with(:foo)
      end

      it "should be delegated #with_options" do
        subject.with_options :foo
        expect(options).to have_received(:with_options).with(:foo)
      end
    end

    describe "chainable api" do
      its(:within) { is_expected.to be subject }
      its(:excluding) { is_expected.to be subject }
      its(:according_to) { is_expected.to be subject }
      its(:checking) { is_expected.to be subject }
      its(:checking_only) { is_expected.to be subject }
      its(:skipping) { is_expected.to be subject }
    end

    describe "#call" do
      let(:page) { spy("page", execute_async_script_fixed: { "violations" => [] }) }
      let(:results) { spy("results") }
      let(:audit) { spy("audit") }

      it "should execute the axe.run JS method" do
        subject.call(page)
        expect(page).to have_received(:execute_async_script_fixed).with(/axe.run/, anything, anything)
      end

      it "should return an audit" do
        expect(subject.call(page)).to be_kind_of Audit
      end

      it "should parse the results" do
        expect(Results).to receive(:new).with({ "violations" => [] }).and_return results
        expect(Audit).to receive(:new).with(instance_of(String), results)
        subject.call(page)
      end

      it "should include the original invocation string" do
        expect(Audit).to receive(:new).with(/axe.run/, instance_of(Results))
        subject.call(page)
      end
    end

    context 'Cuprite' do
      describe "#run_partial_recursive" do
        let(:context) { spy("context") }
        let(:lib) { "{}" }

        let(:page) { spy("page") }

        before :each do
          allow(subject).to receive(:get_frame_context_script).and_return({ "key" => "doesn't matter"})

          subject.instance_variable_set :@context, context
          subject.instance_variable_set :@is_cuprite, true
        end

        it "should throw errorMessage if top level axe.runPartial errors" do
          allow(page).to receive(:execute_async_script_fixed).and_return('{ "errorMessage": "some error" }')

          expect {
            subject.send :run_partial_recursive, page, context, lib, true
          }.to  raise_error /some error/
        end

        it "should throw an error if top level axe.runPartial returns null" do
          allow(page).to receive(:execute_async_script_fixed).and_return(nil)
          expect {
            subject.send :run_partial_recursive, page, context, lib, true
          }.to  raise_error /returned null/
        end

        it "should return array of nil if not top level and axe.runPartial errors" do
          allow(page).to receive(:execute_async_script_fixed).and_return(nil)
          expect(subject.send :run_partial_recursive, page, context, lib, false).to eq [nil]
        end

        it "should return array of nil if not top level and axe.runPartial returns nil" do
          allow(page).to receive(:execute_async_script_fixed).and_return('{ "errorMessage": "some error" }')
          expect(subject.send :run_partial_recursive, page, context, lib, false).to eq [nil]
        end
      end
    end

    context 'Cuprite 1.0' do
      let(:browser) { double("browser", class: double(name: "Ferrum::Browser")) }
      let(:frame) { double("frame", class: double(name: "Ferrum::Frame"), execute: nil) }
      let(:page) do
        double("page", browser:, current_frame: frame, current_window_handle: "original",
                       switch_to_window: nil, close_window: nil)
      end

      it "detects Cuprite from the Ferrum browser" do
        expect(subject.send :is_cuprite?, page).to be true
      end

      it "does not touch Selenium page load timeouts in analyze_post_43x" do
        allow(subject).to receive(:run_partial_recursive).and_return([{}])
        allow(subject).to receive(:within_about_blank_context).and_return({ "violations" => [] })

        expect { subject.analyze_post_43x page, "{}" }.not_to raise_error
      end

      it "takes the window handle from the driver" do
        expect(subject.send :window_handle, page).to eq "original"
      end

      it "opens, uses and closes the about:blank window through the driver" do
        calls = []
        allow(page).to receive(:window_handles).and_return(["original"], ["original", "blank"])
        allow(page).to receive(:switch_to_window) { |handle| calls << [:switch, handle] }
        allow(page).to receive(:close_window) { |handle| calls << [:close, handle] }
        subject.instance_variable_set :@original_window, "original"

        result = subject.send(:within_about_blank_context, page) { calls << [:yield] and :done }

        expect(result).to eq :done
        expect(frame).to have_received(:execute).with("window.open('about:blank', '_blank')")
        expect(calls).to eq [[:switch, "blank"], [:yield], [:close, "blank"], [:switch, "original"]]
      end
    end

    context 'Selenium' do
      describe "#run_partial_recursive" do
        let(:context) { spy("context") }
        let(:lib) { "{}" }

        before :each do
          allow(subject).to receive(:get_frame_context_script).and_return({ "key" => "doesn't matter"})
          subject.instance_variable_set :@context, context
          subject.instance_variable_set :@is_cuprite, false
        end

        it "should throw errorMessage if top level axe.runPartial errors" do
          page = spy("page", execute_async_script_fixed: { "errorMessage" => "some error" })

          expect {
            subject.send :run_partial_recursive, page, context, lib, true
          }.to  raise_error /some error/
        end

        it "should throw an error if top level axe.runPartial returns null" do
          page = spy("page", execute_async_script_fixed: nil)
          expect {
            subject.send :run_partial_recursive, page, context, lib, true
          }.to  raise_error /returned null/
        end

        it "should return array of nil if not top level and axe.runPartial errors" do
          page = spy("page", execute_async_script_fixed: nil)
          expect(subject.send :run_partial_recursive, page, context, lib, false).to eq [nil]
        end

        it "should return array of nil if not top level and axe.runPartial returns nil" do
          page = spy("page", execute_async_script_fixed: { "errorMessage" => "some error" })
          expect(subject.send :run_partial_recursive, page, context, lib, false).to eq [nil]
        end
      end
    end
  end
end
