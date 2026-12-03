class NormalizeSettingsTimeZone < ActiveRecord::Migration[7.2]
  DEFAULT_TIME_ZONE = "Europe/Zurich"

  def up
    normalize_value!

    execute <<~SQL
      ALTER TABLE settings ALTER COLUMN time_zone SET DEFAULT '#{DEFAULT_TIME_ZONE}';
    SQL

    execute <<~SQL
      CREATE OR REPLACE FUNCTION check_settings_time_zone_f()
      RETURNS TRIGGER AS $$
      BEGIN
        IF NOT EXISTS (
          SELECT 1 FROM pg_timezone_names WHERE name = NEW.time_zone
        ) THEN
          RAISE EXCEPTION 'Invalid time zone: %', NEW.time_zone;
        END IF;
        RETURN NEW;
      END;
      $$ LANGUAGE plpgsql;
    SQL

    execute <<~SQL
      CREATE OR REPLACE TRIGGER check_settings_time_zone_t
      BEFORE INSERT OR UPDATE OF time_zone ON settings
      FOR EACH ROW
      EXECUTE FUNCTION check_settings_time_zone_f();
    SQL
  end

  def down
    execute <<~SQL
      DROP TRIGGER IF EXISTS check_settings_time_zone_t ON settings;
      DROP FUNCTION IF EXISTS check_settings_time_zone_f();
      ALTER TABLE settings ALTER COLUMN time_zone SET DEFAULT 'Bern';
    SQL
  end

  private

  def normalize_value!
    select_rows("SELECT id, time_zone FROM settings").each do |id, value|
      iana = resolve(value)
      next if iana == value

      execute <<~SQL
        UPDATE settings SET time_zone = #{quote(iana)} WHERE id = #{quote(id)}
      SQL
    end
  end

  def resolve(value)
    if iana?(value)
      value
    elsif (mapped = ActiveSupport::TimeZone::MAPPING[value]) && iana?(mapped)
      mapped
    else
      DEFAULT_TIME_ZONE
    end
  end

  def iana?(name)
    select_value(<<~SQL).present?
      SELECT 1 FROM pg_timezone_names WHERE name = #{quote(name)}
    SQL
  end
end
