# command-lock-safety Specification

## Purpose

Native Tauri command handlers must never re-enter or nest locks on shared application state from the same thread, so that no user-facing command can freeze the main event loop.

## Requirements

### Requirement: Command handlers take shared state locks exactly once
A native command handler SHALL acquire the shared vault-store lock at most once per invocation and SHALL NOT call, directly or transitively, another function that acquires the same lock while it is held. Handlers needing both settings and secret material SHALL read both through a single lock scope.

#### Scenario: Copying a primary secret
- **WHEN** the user copies an item's primary secret
- **THEN** the command completes without blocking the main thread, regardless of clipboard-clear settings

#### Scenario: Copying a stored key
- **WHEN** the user copies one specific stored key by ID
- **THEN** the command completes without blocking the main thread, regardless of clipboard-clear settings

#### Scenario: Concurrent commands
- **WHEN** two clipboard commands run at the same time
- **THEN** each acquires the lock in turn and both complete, rather than deadlocking

### Requirement: Lock-nesting regression guard
The codebase SHALL include an automated check that fails if a clipboard command's call path acquires the vault-store lock more than once per invocation, so the deadlock pattern cannot silently return.

#### Scenario: Nested locking introduced
- **WHEN** a change makes a command path lock the vault store while it is already locked
- **THEN** the check fails and identifies the offending call path
