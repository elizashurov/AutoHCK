# typed: true
# frozen_string_literal: true

require 'resolv'

module AutoHCK
  class QemuHCK
    # Runs a DC on a workspace overlay for the lifetime of the HLK session.
    class DomainController
      POLL_INTERVAL = 5
      PROBE_TIMEOUT = 2

      def initialize(project, config, options)
        @logger = project.logger
        @project = project
        @config = config
        @options = options
      end

      def start(scope)
        scope.transaction do |resources|
          restore = @project.restored?
          machine = QemuMachine.new(@project, @options)
          snapshot = machine.snapshot_path
          nvram = machine.fw.fetch('nvram')
          restore ? verify_saved_state(snapshot, nvram) : create_session_state(snapshot, nvram)
          @logger.info("Starting DC #{@config.name} from #{snapshot}")
          runner = machine.run(resources, create_snapshot: !restore, boot_from_snapshot: restore)
          runner.keep_snapshot
          wait_ready(runner)
          runner
        end
      end

      private

      def verify_saved_state(snapshot, nvram)
        [snapshot, nvram].each do |path|
          raise InvalidConfigFile, "Missing saved DC state: #{path}. Start a fresh session." unless File.file?(path)
        end
      end

      def create_session_state(snapshot, nvram)
        disk, template = @options.fetch_values('image_name', 'nvram_template')
        [disk, template].each do |path|
          raise InvalidConfigFile, "DC template file not found: #{path}" unless File.file?(path)
        end
        raise InvalidConfigFile, 'DC image and NVRAM refer to the same file' if File.identical?(disk, template)

        raise existing_state_error(snapshot) if File.exist?(snapshot) || File.symlink?(snapshot)

        File.open(nvram, 'wbx', 0o600) { |file| IO.copy_stream(template, file) }
      rescue Errno::EEXIST
        raise existing_state_error(nvram)
      end

      def existing_state_error(path)
        InvalidConfigFile.new("DC state already exists at #{path}. Restore the session or use a new workspace.")
      end

      # Check reachability before Studio starts. Domain preparation verifies AD over WinRM.
      def wait_ready(runner)
        deadline = monotonic_time + @config.boot_timeout
        @logger.info("Waiting for DC #{@config.name} at #{@config.ip}: DNS, Kerberos, LDAP and SMB")
        loop do
          verify_running(runner)
          if services_reachable?
            @logger.info("DC #{@config.name} is reachable: domain DNS records, Kerberos, LDAP and SMB verified")
            return
          end
          if monotonic_time >= deadline
            raise MachineRunError, "DC readiness timed out after #{@config.boot_timeout}s: #{@last_probe_error}"
          end

          sleep POLL_INTERVAL
        end
      end

      def verify_running(runner)
        return if runner.alive?

        runner.wait # Propagate startup errors from the QEMU thread.
        raise MachineRunError, 'DC QEMU exited before the domain services became reachable'
      end

      def services_reachable?
        verify_dns
        [88, 389, 445].each do |port|
          Socket.tcp(@config.ip, port, connect_timeout: PROBE_TIMEOUT, &:close)
        end
        true
      rescue Resolv::ResolvError, Resolv::ResolvTimeout, SystemCallError, IOError, SocketError => e
        @last_probe_error = e.message
        @logger.debug("DC not reachable yet: #{@last_probe_error}")
        false
      end

      def verify_dns
        fqdn = "#{@config.name}.#{@config.domain}"
        Resolv::DNS.open(nameserver: [@config.ip], search: [], ndots: 1) do |dns|
          dns.timeouts = PROBE_TIMEOUT
          verify_host_record(dns, fqdn)
          verify_locator_record(dns, fqdn)
        end
      end

      def verify_host_record(dns, fqdn)
        addresses = dns.getresources("#{fqdn}.", Resolv::DNS::Resource::IN::A)
        return if addresses.any? { |record| record.address.to_s == @config.ip }

        raise Resolv::ResolvError, "#{fqdn} does not resolve to #{@config.ip} on the DC"
      end

      def verify_locator_record(dns, fqdn)
        records = dns.getresources("_ldap._tcp.dc._msdcs.#{@config.domain}.", Resolv::DNS::Resource::IN::SRV)
        return if records.any? { |record| record.port == 389 && record.target.to_s.casecmp?(fqdn) }

        raise Resolv::ResolvError, "Domain LDAP SRV record does not advertise #{fqdn}"
      end

      def monotonic_time
        Process.clock_gettime(Process::CLOCK_MONOTONIC)
      end
    end
  end
end
