# frozen_string_literal: true

require_relative '../../../../lib/all'

describe AutoHCK::QemuHCK, '#domain_controller_vm_options' do
  let(:controller) do
    AutoHCK::Models::DomainController.from_hash(
      'name' => 'EXAMPLE-DC', 'image' => 'EXAMPLE-DC.qcow2', 'nvram' => 'EXAMPLE-DC.nvram',
      'uuid' => '6efc1b2d-a105-4fce-916d-a26c880ef252', 'mac' => '52:54:00:25:dc:20',
      'ip' => '192.168.100.21', 'domain' => 'example.test', 'machine_type' => 'pc'
    )
  end
  let(:manager) do
    described_class.allocate.tap do |instance|
      instance.instance_variable_set(:@platform, double('platform', clients: { 'c1' => double('client') }))
      instance.instance_variable_set(:@id, 2)
      instance.instance_variable_set(:@workspace_path, '/workspace')
      instance.instance_variable_set(:@logger, double('logger'))
      instance.instance_variable_set(:@studio_vm, instance_double(AutoHCK::QemuMachine, config: { 'images_path' => '/images' }))
    end
  end

  it 'resolves DC files through the loaded QEMU image directory' do
    options = manager.domain_controller_vm_options(controller)

    expect(options['image_name']).to eq('/images/EXAMPLE-DC.qcow2')
    expect(options['nvram_template']).to eq('/images/EXAMPLE-DC.nvram')
    expect(options['control_mac']).to eq(controller.mac)
    expect(options['machine_type']).to eq('pc')
  end
end

describe AutoHCK::QemuMachine, 'network device allocation' do
  let(:machine) { described_class.allocate }

  before do
    machine.instance_variable_set(:@nm, double(control_device_command: 'control'))
    machine.instance_variable_set(:@device_commands, [])
    allow(machine).to receive(:full_replacement_map)
    allow(machine).to receive(:option_config).and_return(true)
    allow(machine).to receive(:read_device)
  end

  it 'allocates the debug NIC before test NICs and the world NIC for existing clients' do
    machine.instance_variable_set(:@options, { 'client_id' => 1 })
    expect(machine).to receive(:process_generic_hck_network).with('debug_net_device', :debug_device_command).ordered
    expect(machine).to receive(:process_optional_hck_network).ordered
    expect(machine).to receive(:process_generic_hck_network).with('world_net_device', :world_device_command).ordered

    machine.send(:process_hck_network_command)
  end

  it 'only allocates the control NIC on a DC' do
    machine.instance_variable_set(:@options, { 'control_net_only' => true })
    expect(machine).not_to receive(:process_generic_hck_network)
    expect(machine).not_to receive(:process_optional_hck_network)

    machine.send(:process_hck_network_command)
    expect(machine.instance_variable_get(:@device_commands)).to eq(['control'])
  end
end

describe AutoHCK::QemuHCK::DomainController, 'session storage' do
  let(:logger) { Logger.new(File::NULL) }
  let(:project) { double(logger: logger, restored?: false) }
  let(:config) { double(name: 'EXAMPLE-DC') }
  let(:workspace) { File.join(@dir, 'run') }
  let(:disk) { File.join(@dir, 'dc.qcow2') }
  let(:template) { File.join(@dir, 'dc.nvram') }
  let(:options) do
    { 'id' => 2, 'client_id' => 4, 'fw_type' => 'uefi', 'arch' => 'amd64', 'workspace_path' => workspace,
      'image_name' => disk, 'nvram_template' => template, 'logger' => logger }
  end
  let(:controller) { described_class.new(project, config, options) }
  let(:snapshot) { File.join(workspace, 'dc-snapshot.qcow2') }
  let(:nvram) { File.join(workspace, 'uefi_0002_cl04.nvram') }
  let(:runner) { instance_double(AutoHCK::QemuMachine::Runner) }

  around do |example|
    Dir.mktmpdir do |dir|
      @dir = dir
      example.run
    end
  end

  before do
    Dir.mkdir(workspace)
    File.write(disk, 'base disk')
    File.write(template, 'original firmware variables')
    allow(controller).to receive(:wait_ready)
  end

  def expect_boot(restore:)
    expect(AutoHCK::QemuMachine).to receive(:new).and_wrap_original do |build, *args|
      machine = build.call(*args)
      expect(machine.snapshot_path).to eq(snapshot)
      expect(machine.fw.fetch('nvram')).to eq(nvram)
      expect(machine).to receive(:run).with(anything, create_snapshot: !restore, boot_from_snapshot: restore)
                                      .and_return(runner)
      machine
    end
    expect(runner).to receive(:keep_snapshot)
  end

  def start_dc
    AutoHCK::ResourceScope.open { |scope| controller.start(scope) }
  end

  it 'copies the provisioned NVRAM on a fresh run and keeps the workspace overlay' do
    expect_boot(restore: false)
    expect(start_dc).to be(runner)
    expect(File.read(nvram)).to eq(File.read(template))
    File.write(nvram, 'session firmware variables')
    expect(File.read(template)).to eq('original firmware variables')
  end

  it 'uses the saved disk and firmware together on resume' do
    File.write(snapshot, 'joined domain')
    File.write(nvram, 'saved firmware variables')
    allow(project).to receive(:restored?).and_return(true)

    expect_boot(restore: true)
    start_dc
    expect(File.read(snapshot)).to eq('joined domain')
    expect(File.read(nvram)).to eq('saved firmware variables')
  end

  %i[snapshot nvram].each do |missing|
    it "preserves the other saved file on a fresh run when the #{missing} is missing" do
      existing = missing == :snapshot ? nvram : snapshot
      File.write(existing, 'saved state')

      expect { start_dc }.to raise_error(AutoHCK::InvalidConfigFile, /DC state already exists/)
      expect(File.read(existing)).to eq('saved state')
    end

    it "refuses to resume without the saved #{missing}" do
      File.write(missing == :snapshot ? nvram : snapshot, 'saved state')
      allow(project).to receive(:restored?).and_return(true)

      expect { start_dc }.to raise_error(AutoHCK::InvalidConfigFile, /Missing saved DC state/)
    end
  end
end
