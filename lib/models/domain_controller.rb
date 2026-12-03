# typed: strict
# frozen_string_literal: true

require 'ipaddr'

module AutoHCK
  module Models
    # The DC template must already have Active Directory configured.
    class DomainController < T::Struct
      extend T::Sig
      extend JsonHelper

      const :name, String
      const :image, String
      const :nvram, String
      const :uuid, String
      const :mac, String
      const :ip, String
      const :domain, String
      const :machine_type, String, default: 'q35'
      const :boot_device, String, default: 'ide-storage'
      const :ctrl_net_device, String, default: 'e1000e'
      const :cpus, Integer, default: 4
      const :memory_gb, Integer, default: 8
      const :boot_timeout, Integer, default: 600
      const :readiness_timeout, Integer, default: 600
      const :winrm_port, Integer, default: 5985

      sig { void }
      def validate!
        validate_mac
        validate_ip
        # QEMU treats commas as separators in -drive options, including the overlay path.
        if File.basename(image, '.*').include?(',')
          raise InvalidConfigFile, 'DC disk overlay basename must not contain a comma'
        end
        return if readiness_timeout.positive? && boot_timeout.positive?

        raise InvalidConfigFile, 'DC boot and readiness timeouts must be positive'
      end

      private

      sig { void }
      def validate_ip
        address = IPAddr.new(ip)
        return if address.ipv4? && address.to_s == ip

        raise InvalidConfigFile, 'DC IP must be a plain IPv4 address'
      rescue IPAddr::InvalidAddressError
        raise InvalidConfigFile, 'DC IP must be a plain IPv4 address'
      end

      sig { void }
      def validate_mac
        return if /\A[0-9a-f][02468ace](?::[0-9a-f]{2}){5}\z/i.match?(mac)

        raise InvalidConfigFile, 'DC MAC must be a unicast MAC address'
      end
    end
  end
end
