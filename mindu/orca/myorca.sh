#!/usr/bin/env bash

# Usage:
#   myorca.sh input_file [queue] [nodes]
#
# Queue:
#   s / small       默认
#   c / community
#   h / highio

set -u

usage() {
    cat <<'EOF'
Usage:
  myorca.sh <input_file> [queue] [nodes]

Queue:
  s | small        default
  c | community
  h | highio

Nodes:
  Positive integer; default: 1

Examples:
  myorca.sh test.inp
  myorca.sh test.inp community
  myorca.sh test.inp h 2
Options: -h, --help    Show this help and exit without submitting a job.
EOF
}

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
    usage
    exit 0
fi

if [[ -z "${1:-}" ]]; then
    echo "Error: No ORCA input file provided." >&2
    usage
    exit 1
fi

if (( $# > 3 )); then
    echo "Error: Too many arguments." >&2
    usage
    exit 1
fi

if [[ ! -f "$1" ]]; then
    echo "Error: Input file does not exist: $1" >&2
    exit 1
fi

INPUT_FILE=$(readlink -f -- "$1")
INPUT_DIR=$(dirname -- "$INPUT_FILE")
INPUT_NAME=$(basename -- "$INPUT_FILE")
JOB_NAME=${INPUT_NAME%.*}
LOG_FILE="${JOB_NAME}.log"
ERROR_FILE="orca.err"

case "${2:-}" in
    s|small)
        QUEUE="small"
        ;;
    c|community)
        QUEUE="community"
        ;;
    h|highio)
        QUEUE="highio"
        ;;
    "")
        QUEUE="small"
        ;;
    *)
        echo "Error: Unknown queue: $2" >&2
        usage
        exit 1
        ;;
esac

NODES=${3:-1}
if [[ ! "$NODES" =~ ^[1-9][0-9]*$ ]]; then
    echo "Error: Nodes must be a positive integer: $NODES" >&2
    exit 1
fi

TASKS_PER_NODE=32
TASKS=$((NODES * TASKS_PER_NODE))

printf -v INPUT_DIR_Q '%q' "$INPUT_DIR"
printf -v INPUT_NAME_Q '%q' "$INPUT_NAME"
printf -v LOG_FILE_Q '%q' "$LOG_FILE"
printf -v ERROR_FILE_Q '%q' "$ERROR_FILE"

TMP_SCRIPT="${PWD}/myorca-tmp"

cat > "$TMP_SCRIPT" <<EOF
#!/usr/bin/env bash
#SBATCH --job-name=${JOB_NAME}
#SBATCH --nodes=${NODES}
#SBATCH --ntasks=${TASKS}
#SBATCH --partition=${QUEUE}

echo "Starting ORCA job \$SLURM_JOB_ID at \$(date)"
echo "SLURM_SUBMIT_DIR: \$SLURM_SUBMIT_DIR"
echo "Running on node(s): \$SLURM_NODELIST"
echo "Requested tasks: \$SLURM_NTASKS"

ulimit -s unlimited

if ! source /home/liqh/soft/orca/env.sh; then
    echo "Error: Failed to load the ORCA environment." >&2
    exit 1
fi
export OMPI_MCA_pml=ucx
export OMPI_MCA_btl=^openib

if [[ "\$SLURM_JOB_PARTITION" == "highio" ]]; then
    export TMPDIR="\${HOME}/tmp/\${SLURM_JOB_ID}"
    if ! mkdir -p "\$TMPDIR"; then
        echo "Error: Cannot create TMPDIR: \$TMPDIR" >&2
        exit 1
    fi
    export OMPI_MCA_orte_tmpdir_base="\$TMPDIR"
fi

if ! command -v mpirun >/dev/null 2>&1; then
    echo "Error: mpirun is unavailable." >&2
    exit 1
fi
if [[ "\${ORCA_HOME:-}" != /* || ! -x "\${ORCA_HOME}/orca" ]]; then
    echo "Error: ORCA executable is unavailable." >&2
    exit 1
fi

cd ${INPUT_DIR_Q} || exit 1

"\${ORCA_HOME}/orca" ${INPUT_NAME_Q} > ${LOG_FILE_Q} 2> ${ERROR_FILE_Q}
STATUS=\$?

echo "ORCA job \$SLURM_JOB_ID finished with status \$STATUS at \$(date)"
exit \$STATUS
EOF

chmod 700 "$TMP_SCRIPT"

if ! bash -n "$TMP_SCRIPT"; then
    echo "Error: Generated Slurm script has a syntax error." >&2
    exit 1
fi

echo "Input       : $INPUT_FILE"
echo "ORCA output : $INPUT_DIR/$LOG_FILE"
echo "ORCA error  : $INPUT_DIR/$ERROR_FILE"
echo "Slurm       : slurm-<jobid>.out"
echo "Queue       : $QUEUE"
echo "Nodes       : $NODES"
echo "Tasks       : $TASKS"

if ! command -v sbatch >/dev/null 2>&1; then
    echo "Error: sbatch command not found." >&2
    exit 1
fi

if ! command -v flock >/dev/null 2>&1; then
    echo "Error: flock command not found; cannot safely update Batch.log." >&2
    exit 1
fi

if ! SBATCH_OUTPUT=$(sbatch --parsable "$TMP_SCRIPT"); then
    echo "Error: ORCA job submission failed." >&2
    exit 1
fi

JOB_ID=${SBATCH_OUTPUT%%;*}
if [[ -z "$JOB_ID" ]]; then
    echo "Error: Slurm accepted the job but returned no Job ID." >&2
    exit 1
fi

TIMESTAMP=$(date '+%Y-%m-%d %H:%M:%S')
BATCH_LOG="${INPUT_DIR}/Batch.log"
RECORD="${TIMESTAMP} | ORCA | job_id=${JOB_ID} | job=${JOB_NAME} | partition=${QUEUE} | nodes=${NODES} | processes=${TASKS} | directory=${INPUT_DIR} | input=${INPUT_NAME} | output=${LOG_FILE}"

if ! (
    flock -x 9
    printf '%s\n' "$RECORD" >&9
) 9>> "$BATCH_LOG"; then
    echo "警告：作业已提交，但写入 Batch.log 失败。Job ID: ${JOB_ID}" >&2
fi

echo "Submitted batch job ${JOB_ID}"
