set -euo pipefail
umask 077
cd "$(dirname "$0")/../../../hosts/slade"
key=$HOME/.config/sops/age/slade.age
policy=secrets/.sops.yaml
[[ -t 0 && -t 2 ]] || { echo 'Run interactively in your own terminal' >&2; exit 1; }
for file in "$key" "$policy" secrets/router.enc.yaml; do
  [[ ! -e $file && ! -L $file ]] || { echo "Already exists: $file" >&2; exit 1; }
done
mkdir -p "$(dirname "$key")" secrets
work=$(mktemp -d "$(dirname "$key")/slade.XXXXXXXX")
trap 'rm -f "$work/identity.age" "$work/public"; rmdir "$work"' EXIT
age-keygen 2>"$work/public" | age -p -a -o "$work/identity.age"
recipient=$(awk '/^Public key: age1/ { print $3 }' "$work/public")
[[ $recipient =~ ^age1[a-z0-9]{58}$ ]]
ln "$work/identity.age" "$key"
set -C
printf 'creation_rules:\n  - path_regex: ^router\\.enc\\.yaml$\n    age: %s\n' "$recipient" > "$policy"
