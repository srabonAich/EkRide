#!/bin/bash
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$SCRIPT_DIR"
cd "$PROJECT_DIR"

# Load .env if present
if [ -f "$PROJECT_DIR/.env" ]; then
    set -a
    source "$PROJECT_DIR/.env"
    set +a
fi

export PATH="$HOME/.local/bin:$PATH"

SERVER_PORT="${SERVER_PORT:-8080}"
FRONTEND_PORT="${FRONTEND_PORT:-3000}"
DB_PORT="${DB_PORT:-5434}"
DB_NAME="${DB_NAME:-map_db}"

# Detect current Git branch and commit
CURRENT_BRANCH=$(git rev-parse --abbrev-ref HEAD 2>/dev/null || echo "unknown")
CURRENT_COMMIT=$(git rev-parse HEAD 2>/dev/null || echo "unknown")
SHORT_COMMIT=$(git rev-parse --short HEAD 2>/dev/null || echo "unknown")

# Parse command line options
IS_BG=false
FORCE_REBUILD=false

for arg in "$@"; do
    case "$arg" in
        --background|-d|--bg)
            IS_BG=true
            ;;
        --rebuild|-b|--build)
            FORCE_REBUILD=true
            ;;
    esac
done

echo "=================================================="
echo "          🚀 Starting EkRide Full Stack           "
echo "  🌿 Git Branch: $CURRENT_BRANCH ($SHORT_COMMIT)"
echo "=================================================="

# 1. Start Database if not running
echo "[1/4] Checking Database (PostgreSQL $DB_PORT)..."
"$PROJECT_DIR/scripts/start_db.sh"

# 2. Free ports if occupied
echo "[2/4] Ensuring ports ${SERVER_PORT} & ${FRONTEND_PORT} are free..."
fuser -k "${SERVER_PORT}/tcp" "${FRONTEND_PORT}/tcp" >/dev/null 2>&1 || true
sleep 1

# 3. Synchronize Frontend Web Build with Current Branch
echo "[3/4] Verifying Frontend Web build for branch '$CURRENT_BRANCH'..."
LAST_BUILT_COMMIT=$(cat "$PROJECT_DIR/frontend/build/web/.last_built_commit" 2>/dev/null || echo "")

NEEDS_BUILD=false
BUILD_REASON=""

if [ "$FORCE_REBUILD" = true ]; then
    NEEDS_BUILD=true
    BUILD_REASON="Manual rebuild flag requested (--rebuild)"
elif [ ! -d "$PROJECT_DIR/frontend/build/web" ] || [ ! -f "$PROJECT_DIR/frontend/build/web/main.dart.js" ]; then
    NEEDS_BUILD=true
    BUILD_REASON="No existing web build found"
elif [ -n "$CURRENT_COMMIT" ] && [ "$CURRENT_COMMIT" != "$LAST_BUILT_COMMIT" ]; then
    NEEDS_BUILD=true
    BUILD_REASON="Branch or commit changed (Current: ${SHORT_COMMIT}, Built: ${LAST_BUILT_COMMIT:0:7})"
elif [ -n "$(find "$PROJECT_DIR/frontend/lib" -newer "$PROJECT_DIR/frontend/build/web/main.dart.js" 2>/dev/null | head -n 1)" ]; then
    NEEDS_BUILD=true
    BUILD_REASON="Source files in frontend/lib are newer than web build"
fi

if [ "$NEEDS_BUILD" = true ]; then
    if command -v flutter >/dev/null 2>&1; then
        echo "  📦 Rebuilding Flutter Web for branch '$CURRENT_BRANCH' ($BUILD_REASON)..."
        (cd "$PROJECT_DIR/frontend" && flutter build web --release)
        echo "$CURRENT_COMMIT" > "$PROJECT_DIR/frontend/build/web/.last_built_commit"
        echo "  ✓ Frontend web build updated successfully."
    else
        echo "  ⚠️ Flutter command not found in PATH ($PATH). Serving existing build if available."
    fi
else
    echo "  ✓ Frontend web build is already up to date with branch '$CURRENT_BRANCH'."
fi

mkdir -p "$PROJECT_DIR/logs"

# 4. Start Backend
echo "[4/4] Starting Spring Boot Backend on http://localhost:${SERVER_PORT}..."
cd "$PROJECT_DIR/backend"
setsid mvn spring-boot:run </dev/null > "$PROJECT_DIR/logs/backend.log" 2>&1 &
BACKEND_PID=$!
echo "Backend process launched (PID: $BACKEND_PID, Log: logs/backend.log)"

# Wait for backend to respond
echo -n "Waiting for backend to be online"
BACKEND_ONLINE=false
for i in {1..40}; do
    if curl -s -I "http://localhost:${SERVER_PORT}/api/v1/routes/autocomplete?query=test" >/dev/null 2>&1; then
        echo " ✓"
        echo "✓ Backend is online on http://localhost:${SERVER_PORT}"
        BACKEND_ONLINE=true
        break
    fi
    if ! kill -0 $BACKEND_PID 2>/dev/null; then
        echo " ❌"
        echo "❌ Backend process exited prematurely!"
        echo "Check logs/backend.log for error details:"
        tail -n 25 "$PROJECT_DIR/logs/backend.log"
        exit 1
    fi
    echo -n "."
    sleep 1
done

if [ "$BACKEND_ONLINE" = false ]; then
    echo " ❌"
    echo "❌ Backend failed to respond within 40 seconds!"
    echo "Check logs/backend.log for error details:"
    tail -n 25 "$PROJECT_DIR/logs/backend.log"
    exit 1
fi

# 5. Start Frontend
cd "$PROJECT_DIR"
if [ "$IS_BG" = true ]; then
    nohup setsid python3 "$PROJECT_DIR/scripts/serve_web.py" "$FRONTEND_PORT" </dev/null > "$PROJECT_DIR/logs/frontend.log" 2>&1 &
    FRONTEND_PID=$!
    echo "Frontend process launched (PID: $FRONTEND_PID, Log: logs/frontend.log)"
    for i in {1..10}; do
        if curl -s -I "http://localhost:${FRONTEND_PORT}/" >/dev/null 2>&1; then
            break
        fi
        sleep 0.5
    done
    echo ""
    echo "=================================================="
    echo "  🎉 EkRide started in background (Daemon Mode)!"
    echo "  🌿 Git Branch: $CURRENT_BRANCH ($SHORT_COMMIT)"
    echo "  🌐 Frontend:  http://localhost:${FRONTEND_PORT}"
    echo "  ⚙️  Backend:   http://localhost:${SERVER_PORT}"
    echo "  🗄️  Database:  localhost:${DB_PORT} (${DB_NAME})"
    echo "  🛑 Stop with: ./stop.sh"
    echo "=================================================="
    exit 0
else
    cleanup() {
        echo ""
        echo "Stopping EkRide services (Branch: $CURRENT_BRANCH)..."
        fuser -k "${SERVER_PORT}/tcp" "${FRONTEND_PORT}/tcp" >/dev/null 2>&1 || true
        pkill -f "serve_web.py" 2>/dev/null || true
        pkill -f "ekride-backend" 2>/dev/null || true
        pkill -f "spring-boot:run" 2>/dev/null || true
        echo "✓ All services stopped."
        exit 0
    }
    trap cleanup SIGINT SIGTERM

    echo ""
    echo "=================================================="
    echo "  🎉 EkRide is running successfully!"
    echo "  🌿 Git Branch: $CURRENT_BRANCH ($SHORT_COMMIT)"
    echo "  🌐 Frontend:  http://localhost:${FRONTEND_PORT}"
    echo "  ⚙️  Backend:   http://localhost:${SERVER_PORT}"
    echo "  🗄️  Database:  localhost:${DB_PORT} (${DB_NAME})"
    echo "  📝 Logs:      $PROJECT_DIR/logs/backend.log"
    echo "=================================================="
    echo "  Press Ctrl + C anytime to stop all services."
    echo "=================================================="
    python3 "$PROJECT_DIR/scripts/serve_web.py" "$FRONTEND_PORT"
fi
