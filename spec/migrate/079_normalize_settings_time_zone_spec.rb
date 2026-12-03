require "spec_helper"

ENV["RAILS_ENV"] ||= "test"
require_relative "../../config/environment"
require_relative "../../db/migrate/079_normalize_settings_time_zone"

describe NormalizeSettingsTimeZone do
  before(:all) do
    ActiveRecord::Base.establish_connection(
      adapter: "postgresql",
      host: database_host,
      port: database_port,
      database: database_name,
      username: database_user,
      password: database_password
    )
  end

  after(:all) { migrate(:up) }

  def migrate(direction)
    ActiveRecord::Migration.suppress_messages do
      described_class.new.send(direction)
    end
  end

  def time_zone
    database[:settings].first[:time_zone]
  end

  def migrate_from(value)
    migrate(:down)
    database[:settings].update(time_zone: value)
    migrate(:up)
  end

  {
    "Bern" => "Europe/Zurich",
    "Berlin" => "Europe/Berlin",
    "UTC" => "UTC",
    "America/New_York" => "America/New_York",
    "Foo" => "Europe/Zurich"
  }.each do |from, to|
    example "normalizes #{from} to #{to}" do
      migrate_from(from)
      expect(time_zone).to eq to
    end
  end

  context "after migration" do
    before { migrate_from("Bern") }

    example "rejects non-IANA time zones" do
      expect { database[:settings].update(time_zone: "Foo") }
        .to raise_error(Sequel::DatabaseError, /Invalid time zone: Foo/)
      expect { database[:settings].update(time_zone: "Bern") }
        .to raise_error(Sequel::DatabaseError, /Invalid time zone: Bern/)
    end

    example "accepts IANA time zones" do
      database[:settings].update(time_zone: "Asia/Tokyo")
      expect(time_zone).to eq "Asia/Tokyo"
    end

    example "defaults to Europe/Zurich" do
      default = database.fetch(<<~SQL).first[:column_default]
        SELECT column_default FROM information_schema.columns
        WHERE table_name = 'settings' AND column_name = 'time_zone'
      SQL
      expect(default).to start_with "'Europe/Zurich'"
    end
  end
end
