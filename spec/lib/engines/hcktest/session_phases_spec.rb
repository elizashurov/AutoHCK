# frozen_string_literal: true

require_relative '../../../../lib/all'

describe AutoHCK::HCKTest, 'session phases' do
  let(:engine) { described_class.allocate }
  let(:tests) { instance_double(AutoHCK::HCKTest::Tests) }

  before do
    engine.instance_variable_set(:@project, double(logger: double(error: nil)))
    engine.instance_variable_set(:@tests, tests)
  end

  it 'exports a project with zero selected tests' do
    engine.instance_variable_set(:@test_list, [])
    expect(tests).to receive(:create_project_package)
    expect(tests).to receive(:update_tests_and_results)

    engine.export_test_results
  end
end

describe AutoHCK::HCKTest::Tests, '#update_tests_and_results' do
  it 'skips the result refresh for a manual setup with no HLK target' do
    tests = described_class.allocate
    expect(tests).not_to receive(:update_tests)

    tests.update_tests_and_results
  end
end
