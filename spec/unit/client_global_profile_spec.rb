require_relative "../spec_helper"
require "sift"

describe Sift::Client do
  let(:base) { "https://foobar1:@api.siftscience.com/v3/accounts/ACCT/global_profile" }
  let(:client) { Sift::Client.new(:api_key => "foobar1", :account_id => "ACCT") }
  let(:lookup_url) { "#{base}/lookup" }

  before :each do
    Sift.api_key = nil
  end

  def global_profile_response
    {
      :status => 0,
      :lookback_months => 12,
      :profile_summary => {
        :identity_found => true,
        :has_links => true,
        :link_count => 7,
        :linked_accounts_count_per_industry => { :finances => 3, :internet => 4 }
      },
      :identity_age => {
        :oldest_account_age_timestamp => 1681090536,
        :newest_account_age_timestamp => 1881090536,
        :average_account_age_timestamp => 1781090536
      },
      :user_decisions => {
        :total => 12, :blocked => 2, :watched => 3, :accepted => 6,
        :manual => 4, :auto => 8, :last_type => "BLOCK", :last_timestamp => 1881090536
      },
      :chargebacks => {
        :total => 3, :fraudulent => 2, :other => 1,
        :last_timestamp => 1881090536, :last_fraudulent_timestamp => 1881090536
      },
      :orders => {
        :total => 50, :blocked => 2, :watched => 5, :accepted => 40,
        :last_timestamp => 1881090536, :last_blocked_timestamp => 1881090536
      },
      :transactions => {
        :total => 120, :failed_fraud => 3, :failed_other => 5, :successful => 112,
        :last_timestamp => 1881090536, :last_failed_fraud_timestamp => 1881090536
      },
      :locations => {
        :unique_billing_addresses => 2, :unique_shipping_addresses => 4,
        :distinct_countries_count => 3, :distinct_regions_count => 5,
        :location_connected_accounts => [{ :city => "Kyiv", :region => "30", :country => "UA" }]
      },
      :some_future_field => "ignored"
    }
  end

  def ok_body
    MultiJson.dump(global_profile_response)
  end

  describe "#get_global_profile" do
    it "gets a Global Profile and parses the full response" do
      stub = stub_request(:get, "#{base}/users/user1")
        .to_return(:status => 200, :body => ok_body)

      # Basic auth is matched by WebMock through the "foobar1:@" userinfo in the stubbed URL.
      response = client.get_global_profile("user1")
      expect(stub).to have_been_requested
      expect(response.ok?).to eq(true)
      expect(response.api_status).to eq(0)
      expect(response.body["profile_summary"]["link_count"]).to eq(7)
      expect(response.body["identity_age"]["oldest_account_age_timestamp"]).to eq(1681090536)
      expect(response.body["locations"]["location_connected_accounts"].first)
        .to eq({ "city" => "Kyiv", "region" => "30", "country" => "UA" })
      expect(response.body["locations"]).not_to have_key("location_last_used_timestamp")
    end

    it "sends no query params when options are not set" do
      stub = stub_request(:get, "#{base}/users/user1").with(:query => {})
        .to_return(:status => 200, :body => ok_body)
      client.get_global_profile("user1")
      expect(stub).to have_been_requested
    end

    it "sends global_only and include_own_data when set" do
      stub_request(:get, "#{base}/users/user1?global_only=true&include_own_data=false")
        .to_return(:status => 200, :body => ok_body)
      response = client.get_global_profile("user1", :global_only => true, :include_own_data => false)
      expect(response.ok?).to eq(true)
    end

    it "sends only the option that was set" do
      stub = stub_request(:get, "#{base}/users/user1").with(:query => { "include_own_data" => "true" })
        .to_return(:status => 200, :body => ok_body)
      client.get_global_profile("user1", :include_own_data => true)
      expect(stub).to have_been_requested
    end

    it "percent-encodes user_id and account_id in the path" do
      stub = stub_request(:get, "https://foobar1:@api.siftscience.com/v3/accounts/AC%20CT/global_profile/users/a%2Fb%20c%40d")
        .to_return(:status => 200, :body => ok_body)
      client.get_global_profile("a/b c@d", :account_id => "AC CT")
      expect(stub).to have_been_requested
    end

    ["", "   ", nil, 123].each do |bad|
      it "raises when user_id is #{bad.inspect}, without a network call" do
        expect { client.get_global_profile(bad) }.to raise_error(RuntimeError, "user_id must be a non-blank string")
        expect(a_request(:any, /./)).not_to have_been_made
      end
    end

    it "raises RuntimeError when account_id is nil" do
      expect { Sift::Client.new(:api_key => "foobar1").get_global_profile("user1") }
        .to raise_error(RuntimeError, "account_id cannot be empty")
    end

    it "handles identity_found false with null metric objects" do
      body = { :status => 0, :profile_summary => { :identity_found => false },
               :identity_age => nil, :user_decisions => nil, :chargebacks => nil,
               :orders => nil, :transactions => nil, :locations => nil }
      stub_request(:get, "#{base}/users/user2").to_return(:status => 200, :body => MultiJson.dump(body))

      response = client.get_global_profile("user2")
      expect(response.ok?).to eq(true)
      expect(response.body["profile_summary"]["identity_found"]).to eq(false)
      %w[identity_age user_decisions chargebacks orders transactions locations].each do |k|
        expect(response.body).to have_key(k)
        expect(response.body[k]).to be_nil
      end
    end

    it "exposes a non-zero status from an error body" do
      body = { :status => 53, :error_message => "denied", :error_code => "PERMISSION_DENIED" }
      stub_request(:get, "#{base}/users/user1").to_return(:status => 400, :body => MultiJson.dump(body))

      response = client.get_global_profile("user1")
      expect(response.ok?).to eq(false)
      expect(response.http_status_code).to eq(400)
      expect(response.api_status).to eq(53)
      expect(response.api_error_message).to eq("denied")
      expect(response.body["error_code"]).to eq("PERMISSION_DENIED")
    end
  end

  describe "#get_global_profile_by_attributes" do
    it "looks up by email only and omits phone from the body" do
      stub = stub_request(:post, lookup_url)
        .with(:body => MultiJson.dump({ "email" => "user@example.com" }),
              :headers => { "Content-Type" => "application/json" },
              :query => {})
        .to_return(:status => 200, :body => ok_body)

      response = client.get_global_profile_by_attributes(:email => "user@example.com")
      expect(stub).to have_been_requested
      expect(response.ok?).to eq(true)
      expect(response.body["profile_summary"]["identity_found"]).to eq(true)
    end

    it "omits phone when blank or nil" do
      stub = stub_request(:post, lookup_url)
        .with(:body => MultiJson.dump({ "email" => "user@example.com" }))
        .to_return(:status => 200, :body => ok_body)
      client.get_global_profile_by_attributes(:email => "user@example.com", :phone => "  ")
      client.get_global_profile_by_attributes(:email => "user@example.com", :phone => nil)
      expect(stub).to have_been_requested.twice
    end

    it "trims the email and sends the E.164 phone" do
      stub = stub_request(:post, lookup_url)
        .with(:body => MultiJson.dump({ "email" => "user@example.com", "phone" => "+14806918794" }))
        .to_return(:status => 200, :body => ok_body)
      client.get_global_profile_by_attributes(:email => "  user@example.com ", :phone => "+14806918794")
      expect(stub).to have_been_requested
    end

    it "strips spaces, hyphens, dots and parentheses from the phone before sending" do
      stub = stub_request(:post, lookup_url)
        .with(:body => MultiJson.dump({ "email" => "user@example.com", "phone" => "+14806918794" }))
        .to_return(:status => 200, :body => ok_body)
      client.get_global_profile_by_attributes(:email => "user@example.com", :phone => "+1 (480) 691-8794")
      client.get_global_profile_by_attributes(:email => "user@example.com", :phone => "+1.480.691.8794")
      expect(stub).to have_been_requested.twice
    end

    it "sends global_only when set" do
      stub = stub_request(:post, "#{lookup_url}?global_only=true")
        .to_return(:status => 200, :body => ok_body)
      client.get_global_profile_by_attributes({ :email => "user@example.com" }, :global_only => true)
      expect(stub).to have_been_requested
    end

    it "does not send global_only when not set" do
      stub = stub_request(:post, lookup_url).with(:query => {}).to_return(:status => 200, :body => ok_body)
      client.get_global_profile_by_attributes(:email => "user@example.com")
      expect(stub).to have_been_requested
    end

    it "percent-encodes account_id in the path" do
      stub = stub_request(:post, "https://foobar1:@api.siftscience.com/v3/accounts/AC%20CT/global_profile/lookup")
        .to_return(:status => 200, :body => ok_body)
      client.get_global_profile_by_attributes({ :email => "user@example.com" }, :account_id => "AC CT")
      expect(stub).to have_been_requested
    end

    describe "email validation" do
      [nil, "", "   ", "\t\n"].each do |bad|
        it "raises when email is #{bad.inspect}" do
          expect { client.get_global_profile_by_attributes(:email => bad) }
            .to raise_error(RuntimeError, "email is required")
          expect(a_request(:any, /./)).not_to have_been_made
        end
      end

      it "raises when params is empty or nil" do
        expect { client.get_global_profile_by_attributes({}) }.to raise_error(RuntimeError, "email is required")
        expect { client.get_global_profile_by_attributes(nil) }.to raise_error(RuntimeError, "email is required")
      end

      it "raises when only phone is provided" do
        expect { client.get_global_profile_by_attributes(:phone => "+14806918794") }
          .to raise_error(RuntimeError, "email is required")
        expect(a_request(:any, /./)).not_to have_been_made
      end

      it "raises when email is longer than 320 characters" do
        email = "a" * 309 + "@example.com" # 321 characters
        expect(email.length).to eq(321)
        expect { client.get_global_profile_by_attributes(:email => email) }
          .to raise_error(RuntimeError, "email must be at most 320 characters")
        expect(a_request(:any, /./)).not_to have_been_made
      end

      it "accepts an email of exactly 320 characters" do
        email = "a" * 308 + "@example.com" # 320 characters
        expect(email.length).to eq(320)
        stub_request(:post, lookup_url).to_return(:status => 200, :body => ok_body)
        expect(client.get_global_profile_by_attributes(:email => email).ok?).to eq(true)
      end
    end

    describe "phone validation" do
      ["4806918794", "+1480", "+1234567", "+1234567890123456", "+0123456789", "+1480abc8794",
       "(480) 691-8794", "001 480 691 8794", "+"].each do |bad|
        it "rejects #{bad.inspect} without a network call" do
          expect { client.get_global_profile_by_attributes(:email => "user@example.com", :phone => bad) }
            .to raise_error(RuntimeError, "phone must be in E.164 format, e.g. +14806918794")
          expect(a_request(:any, /./)).not_to have_been_made
        end
      end

      ["+14806918794", "+442071838750", "+61291234567", "+12345678", "+123456789012345"].each do |good|
        it "accepts #{good.inspect}" do
          stub = stub_request(:post, lookup_url)
            .with(:body => MultiJson.dump({ "email" => "user@example.com", "phone" => good }))
            .to_return(:status => 200, :body => ok_body)
          client.get_global_profile_by_attributes(:email => "user@example.com", :phone => good)
          expect(stub).to have_been_requested
        end
      end
    end

    it "handles identity_found false with null metric objects" do
      body = { :status => 0, :profile_summary => { :identity_found => false }, :identity_age => nil,
               :user_decisions => nil, :chargebacks => nil, :orders => nil, :transactions => nil, :locations => nil }
      stub_request(:post, lookup_url).to_return(:status => 200, :body => MultiJson.dump(body))
      response = client.get_global_profile_by_attributes(:email => "user@example.com")
      expect(response.ok?).to eq(true)
      expect(response.body["locations"]).to be_nil
    end

    it "exposes a non-zero status from an error body" do
      body = { :status => 55, :error_message => "email required", :error_code => "INVALID_PARAMETER" }
      stub_request(:post, lookup_url).to_return(:status => 400, :body => MultiJson.dump(body))
      response = client.get_global_profile_by_attributes(:email => "user@example.com")
      expect(response.ok?).to eq(false)
      expect(response.api_status).to eq(55)
      expect(response.body["error_code"]).to eq("INVALID_PARAMETER")
    end
  end

  describe "request options" do
    it "sends basic auth, and honours :api_key and :account_id overrides" do
      stub = stub_request(:get, "https://other:@api.siftscience.com/v3/accounts/OTHER/global_profile/users/user1")
        .with(:basic_auth => ["other", ""])
        .to_return(:status => 200, :body => ok_body)
      client.get_global_profile("user1", :api_key => "other", :account_id => "OTHER", :timeout => 5)
      expect(stub).to have_been_requested
    end

    it "raises when api_key override is empty" do
      expect { client.get_global_profile("user1", :api_key => "") }.to raise_error(RuntimeError, "api_key cannot be empty")
    end

    it "exposes a rate limit error" do
      body = { :status => -4, :error_message => "slow down", :error_code => "RATE_LIMIT_EXCEEDED" }
      stub_request(:post, lookup_url).to_return(:status => 429, :body => MultiJson.dump(body))
      response = client.get_global_profile_by_attributes(:email => "user@example.com")
      expect(response.ok?).to eq(false)
      expect(response.api_status).to eq(-4)
      expect(response.body["error_code"]).to eq("RATE_LIMIT_EXCEEDED")
    end

    it "tolerates unknown response fields" do
      stub_request(:get, "#{base}/users/user1").to_return(:status => 200, :body => ok_body)
      expect(client.get_global_profile("user1").body["some_future_field"]).to eq("ignored")
    end
  end
end
