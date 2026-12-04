#!/usr/bin/env bash

set -euo pipefail

ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
SCRIPT="${ROOT}/mindu/gpaw/mygpaw.sh"
WORKDIR=$(mktemp -d)

cleanup() {
    local status=$?
    rm -rf -- "$WORKDIR"
    exit "$status"
}
trap cleanup EXIT

fail() {
    echo "FAIL: $*" >&2
    exit 1
}

expect_failure() {
    if "$@" >"${WORKDIR}/failure.out" 2>&1; then
        fail "command unexpectedly succeeded: $*"
    fi
}

CALC_DIR="${WORKDIR}/calc dir"
SUCCESS_BIN="${WORKDIR}/success-bin"
FAIL_BIN="${WORKDIR}/fail-bin"
mkdir -p -- "$CALC_DIR" "$SUCCESS_BIN" "$FAIL_BIN"
printf 'from gpaw import GPAW\n' > "${CALC_DIR}/relax.py"
printf 'from gpaw import GPAW\n' > "${CALC_DIR}/bad name.py"

cat > "${SUCCESS_BIN}/sbatch" <<'EOF'
#!/usr/bin/env bash
printf '%s;mock-cluster\n' "${MOCK_JOB_ID:-424242}"
EOF
chmod 755 -- "${SUCCESS_BIN}/sbatch"

cat > "${FAIL_BIN}/sbatch" <<'EOF'
#!/usr/bin/env bash
exit 1
EOF
chmod 755 -- "${FAIL_BIN}/sbatch"

"$SCRIPT" --help >"${WORKDIR}/help.out"
[[ ! -e "${WORKDIR}/mygpaw-tmp" ]] || fail "help created a temporary script"
grep -Fq 'mygpaw.sh <input_file> [queue] [nodes]' "${WORKDIR}/help.out" || fail "help text is missing usage"
expect_failure "$SCRIPT"
expect_failure "$SCRIPT" "${CALC_DIR}/missing.py"
expect_failure "$SCRIPT" "${CALC_DIR}/bad name.py"
expect_failure "$SCRIPT" "${CALC_DIR}/relax.py" unknown
expect_failure "$SCRIPT" "${CALC_DIR}/relax.py" small 0
expect_failure "$SCRIPT" "${CALC_DIR}/relax.py" small 1 extra

(
    cd -- "$WORKDIR"
    PATH="${SUCCESS_BIN}:${PATH}" "$SCRIPT" "${CALC_DIR}/relax.py" h 2
) >"${WORKDIR}/success.out"

TMP_SCRIPT="${WORKDIR}/mygpaw-tmp"
[[ -x "$TMP_SCRIPT" ]] || fail "generated Slurm script is missing or not executable"
grep -Fqx '#SBATCH --job-name=relax' "$TMP_SCRIPT" || fail "job name is missing"
grep -Fqx '#SBATCH --nodes=2' "$TMP_SCRIPT" || fail "node count is missing"
grep -Fqx '#SBATCH --ntasks=64' "$TMP_SCRIPT" || fail "task count is missing"
grep -Fqx '#SBATCH --ntasks-per-node=32' "$TMP_SCRIPT" || fail "per-node task count is missing"
grep -Fqx '#SBATCH --cpus-per-task=1' "$TMP_SCRIPT" || fail "cpus per task is missing"
grep -Fqx '#SBATCH --partition=highio' "$TMP_SCRIPT" || fail "queue abbreviation was not expanded"
grep -Fq 'export PATH=/slurm/bin:/slurm/sbin:/bin:/usr/bin:/usr/local/bin:/sbin:/usr/sbin:/usr/local/sbin:/home/liqh/soft/dftd3:/share/soft/ucx/1.20.1-gcc13.4/bin' "$TMP_SCRIPT" || fail "GPAW PATH is missing"
grep -Fq 'export LD_LIBRARY_PATH=/slurm/lib:/lib64:/usr/lib64:/usr/local/lib64:/share/soft/ucx/1.20.1-gcc13.4/lib' "$TMP_SCRIPT" || fail "GPAW library path is missing"
grep -Fq 'source /home/liqh/soft/.setup_conda' "$TMP_SCRIPT" || fail "Conda setup is missing"
grep -Fq 'conda activate gpaw-26.11' "$TMP_SCRIPT" || fail "Conda environment is missing"
grep -Fq 'source /home/liqh/soft/toolchain/GPAW/install/setup' "$TMP_SCRIPT" || fail "GPAW toolchain setup is missing"
grep -Fq 'export OMPI_MCA_btl="^openib"' "$TMP_SCRIPT" || fail "Open MPI BTL setting is missing"
grep -Fq 'export OMP_NUM_THREADS=1' "$TMP_SCRIPT" || fail "OMP_NUM_THREADS is missing"
grep -Fq 'unset OMP_NUM_THREADS' "$TMP_SCRIPT" && fail "OMP_NUM_THREADS must stay set"
grep -Fq 'srun' "$TMP_SCRIPT" && fail "launcher must not insert srun"
grep -Fq 'mpirun -n 64 gpaw -T python relax.py > log' "$TMP_SCRIPT" || fail "GPAW launch command is incorrect"
bash -n "$TMP_SCRIPT" || fail "generated Slurm script has a syntax error"
grep -Fq 'job_id=424242' "${CALC_DIR}/Batch.log" || fail "Batch.log is missing the parsed Job ID"
grep -Fq 'partition=highio | nodes=2 | processes=64' "${CALC_DIR}/Batch.log" || fail "Batch.log resources are incorrect"
grep -Fq '| GPAW |' "${CALC_DIR}/Batch.log" || fail "Batch.log software name is incorrect"
grep -Fq '| input=relax.py | output=log' "${CALC_DIR}/Batch.log" || fail "Batch.log input or output is incorrect"

(
    cd -- "$WORKDIR"
    PATH="${SUCCESS_BIN}:${PATH}" "$SCRIPT" "${CALC_DIR}/relax.py"
) >"${WORKDIR}/default.out"
grep -Fqx '#SBATCH --nodes=1' "$TMP_SCRIPT" || fail "default node count is incorrect"
grep -Fqx '#SBATCH --ntasks=32' "$TMP_SCRIPT" || fail "default task count is incorrect"
grep -Fqx '#SBATCH --cpus-per-task=1' "$TMP_SCRIPT" || fail "default cpus per task is incorrect"
grep -Fqx '#SBATCH --partition=small' "$TMP_SCRIPT" || fail "default queue is incorrect"
grep -Fq 'mpirun -n 32 gpaw -T python relax.py > log' "$TMP_SCRIPT" || fail "default GPAW launch command is incorrect"

LINES_BEFORE=$(wc -l < "${CALC_DIR}/Batch.log")
if (
    cd -- "$WORKDIR"
    PATH="${FAIL_BIN}:${PATH}" "$SCRIPT" "${CALC_DIR}/relax.py"
) >"${WORKDIR}/submit-failure.out" 2>&1; then
    fail "failed sbatch command unexpectedly succeeded"
fi
[[ "$(wc -l < "${CALC_DIR}/Batch.log")" -eq "$LINES_BEFORE" ]] || fail "failed submission changed Batch.log"

: > "${CALC_DIR}/Batch.log"
for index in $(seq 1 16); do
    submit_dir="${WORKDIR}/submit-${index}"
    mkdir -- "$submit_dir"
    (
        cd -- "$submit_dir"
        MOCK_JOB_ID=$((500000 + index)) PATH="${SUCCESS_BIN}:${PATH}" \
            "$SCRIPT" "${CALC_DIR}/relax.py" >/dev/null
    ) &
done
wait

[[ "$(wc -l < "${CALC_DIR}/Batch.log")" -eq 16 ]] || fail "concurrent Batch.log append lost records"
if grep -Ev '^[0-9-]+ [0-9:]+ \| GPAW \| job_id=5000[0-9]{2} \| job=relax \| partition=small \| nodes=1 \| processes=32 \| directory=.* \| input=relax\.py \| output=log$' "${CALC_DIR}/Batch.log" | grep -q .; then
    fail "concurrent Batch.log append produced a partial record"
fi

echo "PASS mindu GPAW submission script"
