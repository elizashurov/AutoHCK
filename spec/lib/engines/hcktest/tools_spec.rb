# frozen_string_literal: true

require_relative '../../../../lib/all'

describe AutoHCK::Tools, '.client_endpoints' do
  let(:clients) { { 'c1' => double(name: 'CL1', winrm_addr: '192.168.100.2', winrm_port: 5985) } }

  it 'preserves the default credentials and transport unless the caller opts into local accounts' do
    default = described_class.client_endpoints(clients).fetch('CL1')
    local = described_class.client_endpoints(clients, local_user: '.\\Administrator').fetch('CL1')

    expect(default).to eq(addr: '192.168.100.2', port: 5985)
    expect(local).to eq(default.merge(user: 'CL1\\Administrator',
                                      winrm_options: { transport: :negotiate, basic_auth_only: false }))
  end
end

describe AutoHCK::FunctestTools, '#wait_for_client_online' do
  it 'probes the client endpoint supplied to the no-Studio constructor' do
    project = double(logger: Logger.new(File::NULL), config: {}, workspace_path: '/workspace')
    endpoints = { 'CL1' => { addr: '192.168.100.2', port: 5986 } }
    remote_tools = instance_double(AutoHCK::RToolsHCK, run_on_machine: { 'result' => 'Success' })
    allow(AutoHCK::RToolsHCK).to receive(:new).and_return(remote_tools)
    expect(Socket).to receive(:tcp).with('192.168.100.2', 5986, connect_timeout: 2).and_return(double(close: nil))

    described_class.new(project, endpoints).wait_for_client_online('CL1')
  end
end
