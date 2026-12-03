# typed: true
# frozen_string_literal: true

module AutoHCK
  class HCKTest
    # Host credentials for AD operations during setup.
    class DomainAccount
      attr_reader :username, :password

      def initialize(project)
        @username = required_config(project, 'domain_username')
        @password = required_config(project, 'domain_password')
        return if /\A(?!\.\\)[^\\@\s]+[\\@][^\\@\s]+\z/.match?(@username)

        raise InvalidConfigFile, 'domain_username must be domain-qualified, for example SVVP\\Administrator'
      end

      private

      def required_config(project, key)
        value = project.config[key]
        return value if value.is_a?(String) && !value.empty?

        raise InvalidConfigFile, "Domain support requires #{key} in config.json (or its host override)"
      end
    end
  end
end
