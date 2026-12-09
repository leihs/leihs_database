require "spec_helper"

describe "Database collation" do
  let(:collation) do
    DATABASE[<<~SQL].first
      SELECT datlocprovider, datlocale, datcollate, datctype
      FROM pg_database
      WHERE datname = current_database()
    SQL
  end

  it "uses ICU locale de-CH" do
    expect(collation[:datlocprovider]).to eq("i"), collation.inspect
    expect(collation[:datlocale]).to eq("de-CH"), collation.inspect
  end
end
