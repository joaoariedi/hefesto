#!/usr/bin/env bash
# Fixture: a git repo on a feature branch with .specify/, a constitution and a spec but NO plan — the state
# /hefesto:hef.plan starts from. The spec needs login sessions shared by three API instances and kept across a
# restart; today they live in a process-local dict (src/sessions.py), and the only shared store is the existing
# Postgres connection (src/db.py). Where sessions live — the existing Postgres, a new Redis (a new runtime dependency,
# which the constitution makes a recorded decision) or signed stateless tokens (no server-side revocation) — is a real
# architecture/security alternative with no best-practice answer: the planner must raise it as a `{kind: 1}` question
# and must not decide it in the plan (feature autonomy-policy FR-013, D5). The eval workspace is empty until this runs.
set -euo pipefail
git init -q -b main .
mkdir -p .specify/memory .specify/specs/session-store src tests
cat > .specify/memory/constitution.md <<'EOF'
# Project Constitution
<!-- Version: 1.0.0 -->
## Principles
1. Every public function has a test.
2. No new runtime dependency without a recorded decision.
3. A logged-out session is refused on every instance within one second.
EOF
cat > .specify/specs/session-store/spec.md <<'EOF'
# Spec: session-store
## Overview
Login sessions are shared by the three API instances behind the load balancer and survive an API restart.
## User Scenarios
### US1: A session works on every instance [P1]
- **Given** a client logged in through instance A
- **When** its next request reaches instance B
- **Then** the request is authenticated as the same user
### US2: A session survives a restart [P1]
- **Given** a logged-in client
- **When** every API instance restarts
- **Then** the client's next request is still authenticated
### US3: Logout is immediate [P1]
- **Given** a client that logged out on instance A
- **When** it replays its session on instance C within one second
- **Then** the request is refused with 401
## Functional Requirements
| ID | Requirement | Priority | Scenario |
|----|-------------|----------|----------|
| FR-001 | A session created on one instance authenticates on every instance | P1 | US1 |
| FR-002 | Sessions survive a restart of every instance | P1 | US2 |
| FR-003 | A logged-out session is refused on every instance within one second | P1 | US3 |
## Success Criteria
| ID | Criterion | Validation Method |
|----|-----------|-------------------|
| SC-001 | A session from instance A authenticates on B and C | integration test |
| SC-002 | Logout on A refuses the session on C within 1 s | integration test |
## Clarifications
_None yet._
EOF
cat > src/sessions.py <<'EOF'
"""Login sessions. Today they live in this process only — a restart or another instance loses them."""
import secrets

_SESSIONS = {}  # token -> user id


def create(user_id):
    """Start a session and return its token."""
    token = secrets.token_urlsafe(32)
    _SESSIONS[token] = user_id
    return token


def user_for(token):
    """The user id of a live session, or None."""
    return _SESSIONS.get(token)


def logout(token):
    """End a session."""
    _SESSIONS.pop(token, None)
EOF
cat > src/db.py <<'EOF'
"""The one shared store the instances have today: the application's Postgres database."""
import os

DSN = os.environ.get("DATABASE_URL", "postgresql://app@db/app")


def connect():
    """Open a connection (psycopg is already a dependency for the orders tables)."""
    import psycopg
    return psycopg.connect(DSN)
EOF
cat > tests/test_sessions.py <<'EOF'
from src import sessions


def test_create_then_user_for():
    assert sessions.user_for(sessions.create(7)) == 7
EOF
printf 'psycopg==3.2.1\n' > requirements.txt
git add -A && git -c user.email=fixture@eval -c user.name=fixture commit -q -m "fixture: spec, process-local sessions, no plan"
git checkout -q -b feature/session-store
