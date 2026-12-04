#!/usr/bin/env bash

set -u

usage() {
    cat <<'EOF'
Usage:
  mygpaw.sh <input_file> [queue] [nodes]

Queue:
  s | small        default
  c | community
  h | highio

Nodes:
  Positive integer; default: 1

Examples:
  mygpaw.sh relax.py
  mygpaw.sh relax.py community
  mygpaw.sh relax.py h 2
Options: -h, --help    Show this help and exit without submitting a job.
EOF
}

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
    usage
    exit 0
fi

if [[ -z "${1:-}" ]]; then
    echo "Error: No GPAW input file provided." >&2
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
if [[ "$INPUT_FILE" == *$'\n'* || "$INPUT_FILE" == *$'\t'* ]]; then
    echo "Error: Input path must not contain tabs or newlines." >&2
    exit 1
fi
INPUT_DIR=$(dirname -- "$INPUT_FILE")
INPUT_NAME=$(basename -- "$INPUT_FILE")
JOB_NAME=${INPUT_NAME%.*}
if [[ -z "$JOB_NAME" || ! "$JOB_NAME" =~ ^[A-Za-z0-9._-]+$ ]]; then
    echo "Error: Input basename must use only letters, numbers, dots, underscores, and hyphens: $INPUT_NAME" >&2
    exit 1
fi
OUTPUT_FILE="log"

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

CORES_PER_NODE=32
MPI_PROCESSES=$((NODES * CORES_PER_NODE))

printf -v INPUT_DIR_Q '%q' "$INPUT_DIR"
printf -v INPUT_NAME_Q '%q' "$INPUT_NAME"
printf -v OUTPUT_FILE_Q '%q' "$OUTPUT_FILE"

TMP_SCRIPT="${PWD}/mygpaw-tmp"

if ! cat > "$TMP_SCRIPT" <<EOF
#!/usr/bin/env bash
#SBATCH --job-name=${JOB_NAME}
#SBATCH --nodes=${NODES}
#SBATCH --ntasks=${MPI_PROCESSES}
#SBATCH --ntasks-per-node=${CORES_PER_NODE}
#SBATCH --cpus-per-task=1
#SBATCH --partition=${QUEUE}

echo "Starting GPAW job \$SLURM_JOB_ID at \$(date)"
echo "SLURM_SUBMIT_DIR: \$SLURM_SUBMIT_DIR"
echo "Running on node(s): \$SLURM_NODELIST"
printf 'GPAW input: %s\n' ${INPUT_NAME_Q}
echo "Requested tasks: \$SLURM_NTASKS"

ulimit -s unlimited

export PATH=/slurm/bin:/slurm/sbin:/bin:/usr/bin:/usr/local/bin:/sbin:/usr/sbin:/usr/local/sbin:/home/liqh/soft/dftd3:/share/soft/ucx/1.20.1-gcc13.4/bin
export LD_LIBRARY_PATH=/slurm/lib:/lib64:/usr/lib64:/usr/local/lib64:/share/soft/ucx/1.20.1-gcc13.4/lib
if ! source /home/liqh/soft/.setup_conda; then
    echo "Error: Failed to load the Conda setup." >&2
    exit 1
fi
if ! conda activate gpaw-26.11; then
    echo "Error: Failed to activate the gpaw-26.11 environment." >&2
    exit 1
fi
if ! source /home/liqh/soft/toolchain/GPAW/install/setup; then
    echo "Error: Failed to load the GPAW toolchain setup." >&2
    exit 1
fi

export OMPI_MCA_btl="^openib"
export OMP_NUM_THREADS=1

if ! command -v gpaw >/dev/null 2>&1; then
    echo "Error: gpaw is unavailable after loading the GPAW environment." >&2
    exit 1
fi
if ! command -v mpirun >/dev/null 2>&1; then
    echo "Error: mpirun is unavailable after loading the GPAW environment." >&2
    exit 1
fi

cd ${INPUT_DIR_Q} || exit 1

mpirun -n ${MPI_PROCESSES} gpaw -T python ${INPUT_NAME_Q} > ${OUTPUT_FILE_Q}
STATUS=\$?

echo "GPAW job \$SLURM_JOB_ID finished with status \$STATUS at \$(date)"
exit \$STATUS
EOF
then
    echo "Error: Failed to write generated Slurm script: $TMP_SCRIPT" >&2
    exit 1
fi

if ! chmod 700 "$TMP_SCRIPT"; then
    echo "Error: Failed to make generated Slurm script executable: $TMP_SCRIPT" >&2
    exit 1
fi

if ! bash -n "$TMP_SCRIPT"; then
    echo "Error: Generated Slurm script has a syntax error." >&2
    exit 1
fi

echo "Input         : $INPUT_FILE"
echo "GPAW output   : $INPUT_DIR/$OUTPUT_FILE"
echo "Slurm         : slurm-<jobid>.out"
echo "Queue         : $QUEUE"
echo "Nodes         : $NODES"
echo "Tasks         : $MPI_PROCESSES"

if ! command -v sbatch >/dev/null 2>&1; then
    echo "Error: sbatch command not found." >&2
    exit 1
fi

if ! command -v flock >/dev/null 2>&1; then
    echo "Error: flock command not found; cannot safely update Batch.log." >&2
    exit 1
fi

if ! SBATCH_OUTPUT=$(sbatch --parsable "$TMP_SCRIPT"); then
    echo "Error: GPAW job submission failed." >&2
    exit 1
fi

JOB_ID=${SBATCH_OUTPUT%%;*}
if [[ ! "$JOB_ID" =~ ^[0-9]+$ ]]; then
    echo "Error: Slurm returned an invalid Job ID: $SBATCH_OUTPUT" >&2
    exit 1
fi

TIMESTAMP=$(date '+%Y-%m-%d %H:%M:%S')
BATCH_LOG="${INPUT_DIR}/Batch.log"
RECORD="${TIMESTAMP} | GPAW | job_id=${JOB_ID} | job=${JOB_NAME} | partition=${QUEUE} | nodes=${NODES} | processes=${MPI_PROCESSES} | directory=${INPUT_DIR} | input=${INPUT_NAME} | output=${OUTPUT_FILE}"

if ! (
    flock -x 9
    printf '%s\n' "$RECORD" >&9
) 9>> "$BATCH_LOG"; then
    echo "警告：作业已提交，但写入 Batch.log 失败。Job ID: ${JOB_ID}" >&2
fi

echo "Submitted batch job ${JOB_ID}"
