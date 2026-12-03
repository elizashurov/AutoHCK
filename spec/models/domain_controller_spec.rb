# frozen_string_literal: true

require_relative '../../lib/all'

describe AutoHCK::Models::HLKPlatform do
  let(:platform_path) do
    File.join(AutoHCK::HCKTest::PLATFORMS_JSON_DIR, 'Win2025x64_gui_svvp.json')
  end
  let(:raw) { JSON.parse(File.read(platform_path)) }

  it 'accepts the SVVP domain controller configuration' do
    expect { described_class.from_hash(raw) }.not_to raise_error
  end

  it 'accepts a different platform with its own domain controller identity' do
    win2022_path = File.join(AutoHCK::HCKTest::PLATFORMS_JSON_DIR, 'Win2022x64_gui_svvp.json')
    win2022 = JSON.parse(File.read(win2022_path))
    win2022['domain_controller'] = raw['domain_controller'].merge(
      'name' => 'EXAMPLE-DC', 'image' => '/images/EXAMPLE-DC.qcow2',
      'nvram' => '/images/EXAMPLE-DC.nvram', 'ip' => '192.168.100.21',
      'domain' => 'example.test', 'machine_type' => 'pc',
      'boot_device' => 'ide-storage', 'ctrl_net_device' => 'e1000e'
    )

    platform = described_class.from_hash(win2022)

    expect(platform.domain_controller.domain).to eq('example.test')
    expect(platform.disable_credential_guard_for_domain_clients).to be(false)
    expect(platform.domain_controller.machine_type).to eq('pc')
  end

  it 'accepts an IPv4 address on a different subnet at model load' do
    raw['domain_controller']['ip'] = '192.168.101.20'

    expect(described_class.from_hash(raw).domain_controller.ip).to eq('192.168.101.20')
  end

  it 'accepts relative image and NVRAM paths with spaces' do
    raw['domain_controller']['image'] = 'dc images,2025/Domain Controller.qcow2'
    raw['domain_controller']['nvram'] = 'dc images,2025/Domain Controller,2025.nvram'

    dc = described_class.from_hash(raw).domain_controller

    expect(dc.image).to eq(raw['domain_controller']['image'])
    expect(dc.nvram).to eq(raw['domain_controller']['nvram'])
  end

  {
    'an invalid IP address' => ['ip', '192.168.100.256', /plain IPv4 address/],
    'an IPv6 address' => ['ip', '::1', /plain IPv4 address/],
    'an IPv4 address with a prefix length' => ['ip', '192.168.100.20/32', /plain IPv4 address/],
    'a multicast MAC' => ['mac', '53:54:00:25:dc:20', /DC MAC/],
    'a comma in the overlay basename' => ['image', 'images/DC,2025.qcow2', /overlay basename/],
    'a zero boot timeout' => ['boot_timeout', 0, /must be positive/],
    'a zero readiness timeout' => ['readiness_timeout', 0, /must be positive/]
  }.each do |description, (field, value, message)|
    it "rejects #{description}" do
      raw['domain_controller'][field] = value

      expect { described_class.from_hash(raw) }.to raise_error(AutoHCK::InvalidConfigFile, message)
    end
  end

  it 'rejects Credential Guard opt-out without a domain controller' do
    raw.delete('domain_controller')

    expect { described_class.from_hash(raw) }.to raise_error(AutoHCK::InvalidConfigFile, /requires a domain controller/)
  end
end
