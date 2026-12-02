# sift-ruby

The official Ruby bindings for the latest version (v205) of the [Sift API](https://sift.com/developers/docs/java/apis-overview).

## Requirements

  * Ruby 2.7.0 or above.


## Installation

If you want to build the gem from source:

```
$ gem build sift.gemspec
```

Alternatively, you can install the gem from rubygems.org:

```
gem install sift
```

## Usage

### Creating a Client:

```ruby
require "sift"

Sift.api_key = '<your_api_key_here>'
Sift.account_id = '<your_account_id_here>'
client = Sift::Client.new()

##### OR

client = Sift::Client.new(api_key: '<your_api_key_here>', account_id: '<your_account_id_here>')

```

### Sending an event
Send event to Sift.
To learn more about the Events API visit our [developer docs](https://developers.sift.com/docs/ruby/events-api/overview).


**Optional Params**
- `return_score`: `:true` or `:false`
- `return_action`: `:true` or `:false`
- `return_workflow_status`: `:true` or `:false`
- `return_route_info`: `:true` or `:false`
- `force_workflow_run`: `:true` or `:false`
- `include_score_percentiles`: `:true` or `:false`
- `warnings`: `:true` or `:false`
- `abuse_types`: `["payment_abuse", "content_abuse", "content_abuse", "account_abuse", "legacy", "account_takeover"]`
- `return_signals`: list of signal aliases, e.g. `["country", "ip_network"]` (see [Return signals](#return-signals))

**Example:**
```ruby
event = "$transaction"

user_id = "23056"  # User ID's may only contain a-z, A-Z, 0-9, =, ., -, _, +, @, :, &, ^, %, !, $

properties = {
 "$user_id" => user_id,
  "$user_email" => "buyer@gmail.com",
  "$seller_user_id" => "2371",
  "seller_user_email" => "seller@gmail.com",
  "$transaction_id" => "573050",
  "$payment_method" => {
    "$payment_type"    => "$credit_card",
    "$payment_gateway" => "$braintree",
    "$card_bin"        => "542486",
    "$card_last4"      => "4444"
  },
  "$currency_code" => "USD",
  "$amount" => 15230000,
}

response = client.track(event, properties)

response.ok?  # returns true or false
response.body  # API response body
response.http_status_code  # HTTP response code, 200 is ok.
response.api_status  # status field in the return body, Link to Error Codes
response.api_error_message  # Error message associated with status Error Code

# Request a score for the user with user_id 23056
response = client.score(user_id)
```

### Return signals

Pass `return_signals` to `track` to get signal values back in the score response.

- It is only honored together with a synchronous option (`return_score`, `return_action` or `return_workflow_status`); it is not enabled automatically.
- The server accepts at most 15 aliases per request and rejects the whole request beyond that. The SDK does not enforce this limit.
- Blank and duplicate aliases are dropped; if none remain, the parameter is not sent.
- Values in `signals` are always strings (even numeric ones) and may be `nil`. Aliases that failed appear in `signal_errors` with an error string; other aliases are still returned.
- The list of aliases is maintained by Sift; see the Events API [developer docs](https://developers.sift.com/docs/ruby/events-api/overview).

```ruby
response = client.track("$create_order", {
  "$user_id" => "23056",
  "$order_id" => "ORDER-28168441"
}, :return_score => true, :return_signals => ["country", "ip_network", "account_age_days"])

score_response = response.body["score_response"]
score_response["signals"]        # e.g. {"country" => "US", "ip_network" => nil, "account_age_days" => "412.0"}
score_response["signal_errors"]  # e.g. {"is_browser_login" => "NOT_SUPPORTED_FOR_PRODUCT"}
```

### New KYC Signals, Geo & Bot Detection

```ruby
# $verification event with KYC outcome
response = client.track("$verification", {
  "$user_id"            => "23056",
  "$verification_type"  => "$kyc",
  "$status"             => "$success",
  "$kyc" => {
    "$names_match"           => true,
    "$kyc_level"             => "$basic",
    "$bin_nationality_match" => false,
    "$provider"              => "lexisnexis"
  }
})

# $create_account with account-level identity attributes
response = client.track("$create_account", {
  "$user_id"       => "23056",
  "$nationality"   => "US",
  "$year_of_birth" => 1985,
  "$kyc" => {
    "$names_match"       => true,
    "$kyc_level"         => "$full",
    "$provider"          => "prove"
  },
  "$geo" => {
    "$uuid"     => "gc-abc-123",
    "$provider" => "geocomply"
  },
  "$bot_identification" => {
    "$result"   => "$human",
    "$provider" => "datadome"
  }
})

# $login event with geo and bot-detection signals
response = client.track("$login", {
  "$user_id"      => "23056",
  "$login_status" => "$success",
  "$geo" => {
    "$uuid"     => "gc-abc-123",
    "$provider" => "geocomply"
  },
  "$bot_identification" => {
    "$result"   => "$human",
    "$provider" => "datadome"
  }
})

# $transaction event with KYC, geo, and bot-detection signals
response = client.track("$transaction", {
  "$user_id"        => "23056",
  "$amount"         => 15230000,
  "$currency_code"  => "USD",
  "$kyc" => {
    "$names_match"           => true,
    "$bin_nationality_match" => true,
    "$provider"              => "lexisnexis"
  },
  "$geo" => {
    "$uuid"     => "gc-abc-123",
    "$provider" => "geocomply"
  },
  "$bot_identification" => {
    "$result"   => "$suspected",
    "$provider" => "human_security"
  }
})
```

## Decisions

To learn more about the decisions endpoint visit our [developer docs](https://sift.com/developers/docs/ruby/decisions-api/get-decisions).

### List of Configured Decisions

Get a list of your decisions.

**Optional Params**
 - `entity_type`: `:user` or `:order` or `:session` or `:content`
 - `abuse_types`: `["payment_abuse", "content_abuse", "content_abuse",
   "account_abuse", "legacy", "account_takeover"]`

**Returns**

A `Response` object

**Example:**
```ruby
# fetch a list of all your decisions
response = client.decisions({
  entity_type: :user,
  abuse_types: ["payment_abuse", "content_abuse"]
})

# Check that response is okay.
unless response.ok?
  raise "Unable to fetch decisions #{response.api_error_message} " +
    "#{response.api_error_description}"
end

# find a decisions with the id "block_bad_user"
user_decision = response.body["data"].find do |decision|
  decision["id"] == "block_bad_user"
end

# Get the next page

if response.body["has_more"]
  client.decisions(response.body)
end
```


### Apply a decision

Applies a decision to an entity. Visit our [developer docs](http://sift.com/developers/docs/ruby/decisions-api/apply-decision) for more information.

**Required Params:**
- `decision_id`, `source`, `user_id`

**Other Params**
- `order_id`: when applying a decision to an order, you must pass in the `order_id`
- `session_id`: when applying a decision to a session, you must pass in the `session_id`
- `analyst`: when `source` is set to `manual_review`, this field *is required*

**Returns**
`Response` object.

**Examples:**
```ruby
# apply decision to a user
response = client.apply_decision({
  decision_id: "block_bad_user",
  source: "manual_review",
  analyst: "bob@your_company.com",
  user_id: "john@example.com"
})

# apply decision to "john@example.com"'s order
response = client.apply_decision({
  decision_id: "block_bad_order",
  source: "manual_review",
  analyst: "bob@your_company.com",
  user_id: "john@example.com",
  order_id: "ORDER_1234"
})

# apply decision to "john@example.com"'s session
response = client.apply_decision({
  decision_id: "block_bad_session",
  source: "manual_review",
  analyst: "bob@your_company.com",
  user_id: "john@example.com",
  session_id: "SESSION_ID_1234"
})

# apply decision to "john@example.com"'s content
response = client.apply_decision({
  decision_id: "block_bad_session",
  source: "manual_review",
  analyst: "bob@your_company.com",
  user_id: "john@example.com",
  content_id: "CONTENT_ID_1234"
})


# Make sure you handle the response after applying a decision:

if response.ok?
  # do stuff
else
  # Error message
  response.api_error_message

  # Summary of the error
  response.api_error_description

  # hash of errors:
  #  key: field in question
  #  value: description of the issue
  response.api_error_issues
end
```

## Sending a Label

```ruby
# Label the user with user_id 23056 as Bad with all optional fields
response = client.label(user_id, {
  "$is_bad" => true,
  "$abuse_type" => "payment_abuse",
  "$description" => "Chargeback issued",
  "$source" => "Manual Review",
  "$analyst" => "analyst.name@your_domain.com"
})

# Get the status of a workflow run
response = client.get_workflow_status('my_run_id')

# Get the latest decisions for a user
response = client.get_user_decisions('example_user_id')

# Get the latest decisions for an order
response = client.get_order_decisions('example_order_id')

# Get the latest decisions for a session
response = client.get_session_decisions('example_user_id', 'example_session_id')

# Get the latest decisions for an content
response = client.get_content_decisions('example_user_id', 'example_order_id')
```

## PSP Merchant Management API

To learn more about the decisions endpoint visit our [developer docs](https://sift.com/developers/docs/ruby/psp-merchant-management-api).

```ruby
# On-board a PSP merchant summary to Sift Platform.
# Sample psp_merchant_profile
  properties = {
    "id": "merchant_id_01000",
    "name": "Wonderful Payments Inc.",
    "description": "Wonderful Payments payment provider.",
    "address": {
      "name": "Alany",
      "address_1": "Big Payment blvd, 22",
      "address_2": "apt, 8",
      "city": "New Orleans",
      "region": "NA",
      "country": "US",
      "zipcode": "76830",
      "phone": "0394888320"
    },
    "category": "1002",
    "service_level": "Platinum",
    "status": "active",
    "risk_profile": {
      "level": "low",
      "score": 10
    }
  }
response = client.create_psp_merchant_profile(properties)

# Update a merchant summary to reflect changes in the status or service level or address etc.
  properties = {
    "id": "merchant_id_01000",
    "name": "Wonderful Payments Inc.",
    "description": "Wonderful Payments payment provider.",
    "address": {
      "name": "Alany",
      "address_1": "Big Payment blvd, 22",
      "address_2": "apt, 8",
      "city": "New Orleans",
      "region": "NA",
      "country": "US",
      "zipcode": "76830",
      "phone": "0394888320"
    },
    "category": "1002",
    "service_level": "Platinum",
    "status": "active",
    "risk_profile": {
      "level": "low",
      "score": 10
    }
  }
response = client.update_psp_merchant_profile('merchant_id', properties)

# Get the existing PSP merchant summaries.
response = client.get_a_psp_merchant_profile('merchant_id')

# Get all PSP merchant summaries
response = client.get_psp_merchant_profiles()

# Get PSP merchant summaries paginated 
response = client.get_psp_merchant_profiles('batch_size', 'batch_token')
```

## Global Profile API

The Global Profile API returns cross-tenant identity, decision, chargeback, order, transaction and
location signals for a user. The API key needs the `GLOBAL_PROFILE_API` permission. This is a
server-side API: never use the key in client-side or mobile code.

```ruby
client = Sift::Client.new(:api_key => "YOUR_API_KEY", :account_id => "YOUR_ACCOUNT_ID")

# Get the Global Profile for a Sift user id.
response = client.get_global_profile("example_user_id", :global_only => true, :include_own_data => false)
response.body["profile_summary"]["identity_found"]

# Look up a Global Profile by attributes. :email is required, :phone is optional.
response = client.get_global_profile_by_attributes(
  { :email => "user@example.com", :phone => "+14806918794" },
  :global_only => true)
```

**`get_global_profile(user_id, opts = {})`**

* `user_id` (required): non-blank string; it is percent-encoded in the path. A blank value raises
  `RuntimeError` before any request is made.
* `opts[:global_only]`: sent only when set. Server default is `false`.
* `opts[:include_own_data]`: sent only when set. Server default is `true`.

**`get_global_profile_by_attributes(params, opts = {})`**

* `params[:email]` (required): trimmed, then must be non-empty and at most 320 characters. A request
  with only a phone is invalid. A missing or invalid value raises `RuntimeError` before any request is made.
* `params[:phone]` (optional): omitted from the request when absent or blank. When present it must be in
  [E.164](https://en.wikipedia.org/wiki/E.164) format: a leading `+`, then country code and number, 8 to 15
  digits after the `+`, first digit 1-9 (for example `+14806918794`, `+442071838750`, `+61291234567`).
  Spaces, hyphens, dots and parentheses are stripped and the stripped value is sent. National formats such as
  `(480) 691-8794` or `001 480 691 8794` are not accepted and raise `RuntimeError`.
* `opts[:global_only]`: sent only when set. Server default is `false`.
* **Side effect:** A lookup records the supplied email (and phone) in your Sift account as a synthetic user.
  Do not call it for data you do not want recorded.

Both methods accept `:account_id`, `:api_key` and `:timeout` in `opts` to override the client defaults, and
return a `Response` whose `body` is the raw parsed JSON. When `profile_summary.identity_found` is `false`,
`identity_age`, `user_decisions`, `chargebacks`, `orders`, `transactions` and `locations` are `nil`.

Failures are returned as a `Response` with `ok?` false, the HTTP status in `http_status_code`, and the API
`status` in `api_status`; the `error_code` is in `body["error_code"]` (`body` is `nil` if the server returns a non-JSON error body).

| status | error_code | Meaning |
|---|---|---|
| 0 | - | success |
| 51 | INVALID_API_KEY | key malformed or missing |
| 52 | UNAUTHORIZED | key does not belong to `accountId` |
| 53 | PERMISSION_DENIED / ENTITLEMENT_REQUIRED | key lacks `GLOBAL_PROFILE_API`, or tenant not entitled |
| 55 | INVALID_PARAMETER | bad parameter (blank user id, missing email, etc.) |
| -4 | RATE_LIMIT_EXCEEDED | per-account limit; retry with backoff |
| -1 | SERVER_ERROR | unexpected error |

## Response Object

All requests to our apis will return a `Response` instance.

### Public Methods:
- `ok?` returns `true` when the response is a `200`-`299`, `false` if it isn't
- `body` returns a hash representation of the json body returned.
- `api_error_message` returns a string describing the api error code.
- `api_error_description` a summary of the error that occured.
- `api_error_issues` a hash describing the items the error occured. The `key` is the item and the `value` is the description of the error.


## Building

Building and publishing the gem is captured by the following steps:

```ruby
$ gem build sift.gemspec
$ gem push sift-<current version>.gem

$ bundle
$ rake -T
$ rake build
$ rake install
$ rake release
```


## Testing

To run the various tests use the rake command as follows:

```ruby
$ rake spec
```

## Integration testing app

For testing the app with real calls it is possible to run the integration testing app,
it makes calls to almost all our public endpoints to make sure the library integrates
well. At the moment, the app is run on every merge to master

#### How to run it locally

1. Add env variable `ACCOUNT_ID` with the valid account id
2. Add env variable `API_KEY` with the valid Api Key associated from the account
3. Run the following under the project root folder
```
# Install the budle locally
bundle check || bundle install
# Run the app
bundle exec ruby test_integration_app/main.rb
```