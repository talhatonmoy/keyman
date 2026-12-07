# model-connectivity-testing Specification

## Purpose

Lets users verify individual configured models through an OpenAI-compatible provider using a chosen stored API key, with bounded requests and feedback that never exposes secrets.

## Requirements

### Requirement: Per-model test availability
Public provider details SHALL show a Test Model action beside every non-empty model when the credential has a valid HTTP(S) base URL and at least one stored API key.

#### Scenario: Ready to test
- **WHEN** public details show a credential with base URL "https://api.example.com/v1", one stored key, and three models
- **THEN** each model row has an enabled Test Model action

#### Scenario: Missing prerequisites
- **WHEN** the base URL is empty or invalid, or no stored key remains
- **THEN** model testing is unavailable and the interface explains which prerequisite is missing

### Requirement: Explicit test key selection
A model test SHALL identify the API key it will authenticate with, and credentials with multiple keys SHALL let the user change that key before starting a test.

#### Scenario: Single-key test
- **WHEN** a user starts a model test on a single-key credential
- **THEN** the request uses that key and its reference or positional label is visible as the selected test key

#### Scenario: Choose among multiple keys
- **WHEN** a user chooses "Backup" as the test key and starts a test
- **THEN** that specific key authenticates the request without being displayed or copied automatically

#### Scenario: Selected key is removed
- **WHEN** the currently selected test key is removed from the credential
- **THEN** no further test uses it and selection moves to an available key or testing becomes unavailable

### Requirement: OpenAI-compatible chat completion request
A test SHALL send one explicit, non-streaming POST to the base URL joined with `/chat/completions`, authenticating with the selected key and identifying the chosen model in the JSON request.

#### Scenario: URL joining
- **WHEN** a user tests a model with base URL "https://api.example.com/v1/"
- **THEN** the request target is exactly "https://api.example.com/v1/chat/completions"

#### Scenario: Request content
- **WHEN** a user tests model "gpt-example" with a selected key
- **THEN** the request uses Bearer authorization and a minimal JSON chat request containing model "gpt-example", a short user message, disabled streaming, and a bounded completion length

### Requirement: User-initiated model testing only
The app SHALL NOT send a provider model-test request merely because a vault unlocks, a card expands, a credential saves, or test results render.

#### Scenario: Expand details
- **WHEN** a user opens public details containing models
- **THEN** no model-test network request starts until the user activates a Test Model action

### Requirement: Independent test lifecycle feedback
Each initiated test SHALL show loading and then success or failure for its model and selected key, without confusing results from another test or stale credential configuration.

#### Scenario: Test succeeds
- **WHEN** the provider returns a successful valid chat-completion response
- **THEN** the initiating row shows a success result and loading ends

#### Scenario: Two models are tested independently
- **WHEN** tests for two models overlap and only the second succeeds
- **THEN** each row displays its own outcome and no success is assigned to the failed model

#### Scenario: Credential changes during a test
- **WHEN** the tested model or selected key is removed before its response arrives
- **THEN** the stale result is discarded rather than attached to a replacement model or key

### Requirement: Safe failure handling
Timeouts, transport failures, invalid responses, and provider errors SHALL produce concise feedback without exposing authorization values, raw response bodies, or secrets echoed by a provider.

#### Scenario: Provider rejects a key
- **WHEN** the provider responds with HTTP 401 and a body containing diagnostic text
- **THEN** the row shows failure with status 401 and does not display or log the raw body or key value

#### Scenario: Request times out
- **WHEN** no response arrives within the configured request timeout
- **THEN** loading ends, the row reports a timeout, and the user can retry explicitly

#### Scenario: Provider returns malformed success
- **WHEN** the provider returns a successful HTTP status with an unreadable chat-completion response
- **THEN** the row reports an invalid response rather than presenting the model as verified

### Requirement: Test results are ephemeral
Model-test outcomes SHALL remain session-only UI state and SHALL NOT alter credential secrets or imply ongoing provider health monitoring.

#### Scenario: Close public details after testing
- **WHEN** a successful test result has been shown and public details later close
- **THEN** no health status is added to persisted credential metadata and no automatic retest is scheduled
