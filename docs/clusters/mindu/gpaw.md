# GPAW

本页提交命令支持将 `-h` 或 `--help` 作为第一个参数查看用法、参数及默认设置；查看帮助不会提交作业或生成文件。

提交时会在当前目录生成并保留完整的 `mygpaw-tmp`，可执行 `sbatch mygpaw-tmp` 重提相同作业；再次运行 `mygpaw.sh` 会覆盖该文件。直接重提不会追加 `Batch.log`。

1. 使用 Conda 环境 `gpaw-26.11`。作业先执行 `source /home/liqh/soft/.setup_conda`，再执行 `conda activate gpaw-26.11`，然后执行 `source /home/liqh/soft/toolchain/GPAW/install/setup`
2. 加载前覆盖重建 `PATH` 和 `LD_LIBRARY_PATH`。`PATH` 包含 `/home/liqh/soft/dftd3` 和 `/share/soft/ucx/1.20.1-gcc13.4/bin`；`LD_LIBRARY_PATH` 包含 `/share/soft/ucx/1.20.1-gcc13.4/lib`
3. 任一环境加载失败，或加载后找不到 `gpaw` 或 `mpirun` 时，作业立即退出
4. 必须提供一个存在的 GPAW Python 输入文件
5. 输入文件基本名只能包含英文字母、数字、点、下划线和连字符
6. 支持三个分区：`small`、`community`、`highio`
7. 分区支持简写：`s`、`c`、`h`；默认使用 `small`。作为第二个参数的 `h` 表示 `highio`；只有第一个参数是 `-h` 或 `--help` 时才显示帮助
8. 支持指定节点数，默认使用 1 个节点；节点数必须是正整数
9. 每个节点固定申请 32 个 MPI 进程，任务总数等于节点数乘以 32。显式设置 `--ntasks-per-node=32` 和 `--cpus-per-task=1`
10. 在加载 GPAW 环境之后固定设置 `OMP_NUM_THREADS=1` 和 `OMPI_MCA_btl=^openib`。脚本不设置或清除 `MKL_*`、`OPENBLAS_*`、`KMP_*`
11. 计算命令是 `mpirun -n <任务总数> gpaw -T python <输入文件名> > log`。不使用 `srun`，也不附加其他 `mpirun` 参数
12. 作业在输入文件所在目录中运行。Slurm 作业名称使用输入文件名去掉扩展名后的名称
13. GPAW 标准输出覆盖写入该目录中的 `log`；标准错误留给 Slurm 的 `slurm-<jobid>.out`。GPAW 自己写出的结果文件也在该目录
14. 作业脚本返回 `mpirun` 的退出码
15. Slurm 成功接收作业后，按照集群通用格式追加输入目录中的 `Batch.log`

## 调用方式

```text
mygpaw.sh <input_file> [queue] [nodes]
```

示例：

```text
mygpaw.sh relax.py
mygpaw.sh relax.py community
mygpaw.sh relax.py h 2
```
