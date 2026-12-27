#!/usr/bin/env bash
# What run.sh starts in the container. Runs the command as a user on a copy
# of /src and leaves the logs of the tests in /out.
#
# Nothing runs systemd here, so there is no GDM and no logind. GNOME Shell
# builds its lock screen only when it finds both on the system bus and
# /run/systemd/seats on disk, and the tests lock the screen, so fake-login.js
# answers for them.
set -Eeuo pipefail

here=$(cd "$(dirname "$0")" && pwd)
user=tester
home=/home/$user

dbus-uuidgen --ensure=/etc/machine-id
install -D -m 644 "$here/login.conf" /etc/dbus-1/system.d/login.conf
mkdir -p /run/dbus /run/systemd/seats
dbus-daemon --system --fork --nopidfile
gjs -m "$here/fake-login.js" > /tmp/fake-login.log 2>&1 &
for name in org.freedesktop.login1 org.gnome.DisplayManager; do
  gdbus wait --system --timeout 15 "$name" || {
    cat /tmp/fake-login.log >&2
    printf 'container: nothing answers for %s\n' "$name" >&2
    exit 1
  }
done

useradd -m -u 1000 "$user"
install -d -m 700 -o "$user" -g "$user" /run/user/1000
# Without what the host built, and without its git directory: in a worktree
# that is a file that points outside the container. The tests only ask git
# where the tree starts.
mkdir "$home/src"
tar -C /src --exclude=./.git --exclude=./.agents/brain --exclude=./build --exclude=./dist \
  --exclude=./node_modules -cf - . | tar -C "$home/src" -xf -
git -C "$home/src" init -q
chown -R "$user:$user" "$home/src"
printf 'container: %s, %s\n' "$(gnome-shell --version)" "$(ghostty --version | head -1)"

cd "$home/src"
status=0
runuser -u "$user" -- env HOME="$home" XDG_RUNTIME_DIR=/run/user/1000 PATH=/usr/local/bin:/usr/bin "$@" || status=$?
for kind in headless process; do
  [[ -d build/$kind ]] || continue
  mkdir -p "/out/$kind"
  find "build/$kind" -maxdepth 1 -type f \( -name '*.log' -o -name '*.txt' -o -name '*.png' \) \
    -exec cp {} "/out/$kind/" \;
done
cp /tmp/fake-login.log /out/
exit "$status"
