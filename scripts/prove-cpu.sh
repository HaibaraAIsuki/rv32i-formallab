#!/usr/bin/env bash
# Use the base ISA models from a pinned upstream riscv-formal revision.
set -euo pipefail
revision=c992aa61fdfe0846c5ed90324c596202a1c69b76
mkdir -p build
models=${RISCV_FORMAL_DIR:-build/riscv-formal}
if [[ ! -d "$models" && -z ${RISCV_FORMAL_DIR:-} ]]; then
    staging=$(mktemp -d build/riscv-formal.XXXXXXXX)
    trap 'rm -rf "$staging"' EXIT
    git init -q "$staging"
    git -C "$staging" fetch -q --depth=1 https://github.com/YosysHQ/riscv-formal "$revision"
    git -C "$staging" checkout -q --detach FETCH_HEAD
    mv -T "$staging" "$models" || [[ -d "$models" ]]
fi
if [[ $(git -C "$models" rev-parse HEAD) != "$revision" ]]; then
    echo "Expected riscv-formal revision $revision in $models" >&2
    exit 1
fi
sources=("$models/insns/isa_rv32i.v")
while read -r name; do
    sources+=("$models/insns/insn_$name.v")
done < "$models/insns/isa_rv32i.txt"
cat "${sources[@]}" > build/rv32i_models.v
"${SBY:-sby}" -f --prefix build/cpu_formal formal/cpu.sby
