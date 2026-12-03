# frozen_string_literal: true

require_relative '../../../../lib/all'

describe AutoHCK::HCKTest::DomainAccount do
  let(:controller) { double('DC', domain: 'svvp.test') }
  let(:platform) { double('platform', domain_controller: controller) }
  let(:config) { { 'domain_username' => 'SVVP\\Administrator', 'domain_password' => 'example-secret' } }
  let(:project) { double('project', engine_platform: platform, config: config) }

  it 'uses the domain-qualified username and password for domain setup' do
    account = described_class.new(project)

    expect(account.username).to eq('SVVP\\Administrator')
    expect(account.password).to eq('example-secret')
  end

  it 'accepts a domain UPN' do
    config['domain_username'] = 'operator@svvp.test'

    expect(described_class.new(project).username).to eq('operator@svvp.test')
  end

  it 'rejects a missing host password' do
    config.delete('domain_password')

    expect { described_class.new(project) }.to raise_error(AutoHCK::InvalidConfigFile, /domain_password/)
  end

  it 'rejects an unqualified username for domain setup' do
    config['domain_username'] = 'Administrator'

    expect { described_class.new(project) }.to raise_error(AutoHCK::InvalidConfigFile, /domain-qualified/)
  end
end
