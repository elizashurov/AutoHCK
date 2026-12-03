# frozen_string_literal: true

require_relative '../../../../lib/all'

describe AutoHCK::HCKTest, 'session phases' do
  let(:engine) { described_class.allocate }
  let(:tests) { instance_double(AutoHCK::HCKTest::Tests) }
  let(:failure) { AutoHCK::EngineError.new('basic phase failed') }

  before do
    engine.instance_variable_set(:@project, double(logger: double(error: nil)))
    engine.instance_variable_set(:@tests, tests)
  end

  [false, true].each do |domain|
    it "preserves the first failure and attempts export with domain mode #{domain}" do
      allow(engine).to receive(:domain_mode?).and_return(domain)
      expect(engine).to receive(:run_tests_without_config).and_raise(failure)
      if domain
        expect(engine).not_to receive(:run_tests_with_config)
      else
        expect(engine).to receive(:run_tests_with_config)
      end
      expect(tests).to receive(:create_project_package)
      expect(tests).to receive(:update_tests_and_results)

      expect { engine.run_fresh_session }.to raise_error(failure)
    end
  end

  it 'exports a project with zero selected tests' do
    engine.instance_variable_set(:@test_list, [])
    expect(tests).to receive(:create_project_package)
    expect(tests).to receive(:update_tests_and_results)

    engine.export_test_results
  end
end

describe AutoHCK::HCKTest, '#run_clients_and_configure_setup' do
  let(:engine) { described_class.allocate }
  let(:test_options) { double(manual: false) }
  let(:project) { double(logger: double(warn: nil, info: nil), options: double(test: test_options)) }
  let(:failure) { AutoHCK::HCKTest::DomainPreparation::PreparationError.new('domain join failed') }

  before { engine.instance_variable_set(:@project, project) }

  it 'keeps domain overlays and closes clients after a single failed setup attempt' do
    studio = double(tools: nil)
    client = double(close: nil)
    preparation = instance_double(AutoHCK::HCKTest::DomainPreparation)
    engine.instance_variable_set(:@studio, studio)
    engine.instance_variable_set(:@clients, { 'CL1' => client })
    allow(engine).to receive(:domain_mode?).and_return(true)
    allow(AutoHCK::HCKTest::DomainPreparation).to receive(:new).and_return(preparation)
    expect(engine).to receive(:run_clients).once { |scope, _options| scope << client }
    expect(studio).to receive(:keep_snapshot).ordered
    expect(client).to receive(:keep_snapshot).ordered
    expect(preparation).to receive(:configure).with(studio, allow_join: true, wait_for_pool: true).ordered.and_raise(failure)

    AutoHCK::ResourceScope.open do |scope|
      expect { engine.run_clients_and_configure_setup(scope) }.to raise_error(failure)
      expect(client).to have_received(:close).once
    end
  end

  it 'uses the existing setup retry limit for a platform without a domain controller' do
    allow(engine).to receive(:domain_mode?).and_return(false)
    allow(engine).to receive(:configure_setup_and_synchronize).and_raise(AutoHCK::EngineError, 'setup failed')
    expect(engine).to receive(:run_clients).exactly(described_class::AUTOHCK_RETRIES).times

    AutoHCK::ResourceScope.open do |scope|
      expect { engine.run_clients_and_configure_setup(scope) }.to raise_error(AutoHCK::EngineError, 'setup failed')
    end
  end
end

describe AutoHCK::HCKTest::Tests, '#update_tests_and_results' do
  it 'skips the result refresh for a manual setup with no HLK target' do
    tests = described_class.allocate
    expect(tests).not_to receive(:update_tests)

    tests.update_tests_and_results
  end
end
