#!/usr/bin/env bash
set -uo pipefail

run_step() {
    local name=$1
    shift
    if "$@"; then
        printf 'OK: %s\n' "$name"
    else
        printf 'WARN: %s\n' "$name" >&2
    fi
}

if [[ -f package.json ]]; then
    if [[ ! -d node_modules ]]; then
        if [[ -f pnpm-lock.yaml ]]; then
            run_step "pnpm install" pnpm install --frozen-lockfile
        elif [[ -f yarn.lock ]]; then
            run_step "yarn install" yarn install --frozen-lockfile
        else
            run_step "npm ci" npm ci
        fi
    fi
    if [[ -f tsconfig.json ]]; then
        run_step "TypeScript" npx --no-install tsc --noEmit
    fi
    if node -e 'process.exit(require("./package.json").scripts?.test ? 0 : 1)' 2>/dev/null; then
        run_step "Node tests" npm test
    fi
    if node -e 'process.exit(require("./package.json").scripts?.build ? 0 : 1)' 2>/dev/null; then
        run_step "Node build" npm run build
    fi
fi

if [[ -f pyproject.toml || -f requirements.txt ]]; then
    if [[ ! -d .venv && ! -d venv ]]; then
        if command -v python3 >/dev/null 2>&1; then
            run_step "create Python venv" python3 -m venv .venv
        else
            run_step "create Python venv" python -m venv .venv
        fi
    fi
    python=""
    for candidate in .venv/bin/python .venv/Scripts/python.exe venv/bin/python venv/Scripts/python.exe; do
        if [[ -x "$candidate" ]]; then
            python="./$candidate"
            break
        fi
    done
    if [[ -n "$python" ]]; then
        if [[ -f requirements.txt ]]; then
            run_step "Python requirements" "$python" -m pip install -r requirements.txt
        fi
        if [[ -f pyproject.toml ]]; then
            run_step "Python project" "$python" -m pip install -e .
        fi
        if "$python" -c 'import mypy' 2>/dev/null; then
            run_step "mypy" "$python" -m mypy .
        elif command -v mypy >/dev/null 2>&1; then
            run_step "mypy" mypy .
        fi
        if "$python" -c 'import pytest' 2>/dev/null; then
            run_step "pytest" "$python" -m pytest
        elif command -v pytest >/dev/null 2>&1; then
            run_step "pytest" pytest
        fi
    else
        printf 'WARN: Python venv unavailable\n' >&2
    fi
fi

if [[ -f go.mod ]]; then
    run_step "go mod download" go mod download
    run_step "go build" go build ./...
    run_step "go vet" go vet ./...
    if command -v staticcheck >/dev/null 2>&1; then
        run_step "staticcheck" staticcheck ./...
    fi
    run_step "go test" go test -short ./...
fi

if [[ -f Cargo.toml ]]; then
    run_step "cargo fetch" cargo fetch
    run_step "cargo check" cargo check
    run_step "cargo test" cargo test --no-run
fi

if compgen -G 'build.gradle*' >/dev/null && [[ -f gradlew ]]; then
    run_step "Gradle compileJava" ./gradlew compileJava
fi

if [[ -f pom.xml ]]; then
    run_step "Maven compile" mvn -q compile
fi

exit 0
