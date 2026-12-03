# frozen_string_literal: true

require_relative '../../../lib/all'

describe AutoHCK::RToolsHCK, '#queue_test' do
  let(:tools) { described_class.allocate }
  let(:ether) { instance_double(AutoHCK::Ether) }
  let(:args) { %w[test target project CL1 pool] }

  before do
    tools.instance_variable_set(:@json, true)
    tools.instance_variable_set(:@toolshck_ether, ether)
    allow(tools).to receive(:log_action_call)
  end

  it 'escapes apostrophes and non-ASCII for the Studio command channel' do
    expected = "-parameters '{\"LLU\":\"O''Brien\\u2019\"}'"
    expect(ether).to receive(:cmd).with(include(expected)).and_return('{"result":"Success"}')

    tools.queue_test(*args, nil, { 'LLU' => "O'Brien’" })
  end

  it 'reports the Studio failure message' do
    expect(ether).to receive(:cmd).with(include('BusParams'))
      .and_return('{"result":"Failure","message":"invalid bus"}')

    expect(tools.queue_test(*args, nil, { 'BusParams' => '2.0.0' }).fetch('message')).to eq('invalid bus')
  end

  it 'redacts the decoded LLU password from a Studio failure' do
    password = "example's \"credential\""
    expect(ether).to receive(:cmd).with(include('Password_LLU', "example''s"))
      .and_return(JSON.generate('result' => 'Failure', 'message' => "Logon failed for #{password}"))

    expect(tools.queue_test(*args, nil, { 'Password_LLU' => password }).fetch('message'))
      .to eq('Logon failed for [redacted]')
  end

  it 'redacts the serialized LLU password from a transport exception and discards the original cause' do
    password = "example's credential"
    expect(ether).to receive(:cmd) do |command|
      raise AutoHCK::EtherError.new('ether/cmd'), "cmd (#{command}) failed with error execution expired"
    end
    expect(tools).to receive(:action_exception_handler) do |error|
      expect(error.message).to include('queuetest', 'Password_LLU', '[redacted]', 'execution expired')
      expect(error.message).not_to include("example''s credential")
      expect(error.cause).to be_nil
    end

    tools.queue_test(*args, nil, { Password_LLU: password })
  end
end
