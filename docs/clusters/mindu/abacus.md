# ABACUS

本页所有提交命令均支持将 `-h` 或 `--help` 作为第一个参数查看用法；查看帮助不会提交作业或生成文件。

提交时会在当前计算目录生成并保留完整的 `myabacus-tmp`，可执行 `sbatch myabacus-tmp` 重提相同作业；再次运行 `myabacus.sh` 会覆盖该文件。

1. 从包含 ABACUS `INPUT` 文件的计算目录运行脚本
2. 使用 ABACUS 3.11.0-beta15，入口为 `abacus`
3. 默认使用 `small` 分区；支持 `small`、`community`、`highio` 及 `s`、`c`、`h` 简写
4. 默认申请 1 个节点；节点数必须是正整数
5. 每个节点申请 32 个 MPI 进程，每个进程 1 个 CPU 核
6. 固定设置 `OMPI_MCA_btl=^openib` 和 `OMP_NUM_THREADS=1`
7. `highio` 分区将 `TMPDIR` 和 `OMPI_MCA_orte_tmpdir_base` 设置为 `${HOME}/tmp/${SLURM_JOB_ID}`，并在作业启动时创建该目录
8. 使用 `mpirun -n <节点数×32> abacus` 启动作业
9. 标准输出覆盖写入任务目录的 `log`，标准错误写入 `abacus.err`；Slurm 输出保留在提交目录的 `slurm-<jobid>.out`
10. Slurm 成功接收作业后，以文件锁向任务目录的 `Batch.log` 追加提交记录

## 调用方式

```text
myabacus.sh [queue] [nodes]
```

示例：

```bash
myabacus.sh
myabacus.sh community
myabacus.sh h 2
```
