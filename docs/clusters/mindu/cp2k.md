# CP2K

本页所有提交命令均支持将 `-h` 或 `--help` 作为第一个参数查看用法、参数及默认设置；查看帮助不会提交作业或生成文件。

提交时会在当前目录生成并保留完整的 `mycp2k-tmp`，可执行 `sbatch mycp2k-tmp` 重提相同作业；再次运行 `mycp2k.sh` 会覆盖该文件。

1. 必须提供一个存在的 CP2K 输入文件
2. 支持三个分区：`small`、`community`、`highio`
3. 分区支持简写：`s`、`c`、`h`
4. 默认使用 `small` 分区
5. 支持指定节点数，默认使用 1 个节点；节点数必须是正整数
6. 每个节点固定使用 32 个核心
7. MPI 进程总数等于节点数乘以 32
8. 固定设置 `OMP_NUM_THREADS=1`
9. Slurm 作业名称使用输入文件名去掉扩展名后的名称
10. 通过 `PATH` 检查并使用命令名 `cp2k.psmp`，不构造 CP2K 可执行文件的绝对路径
11. 标准输出写入与输入文件同名的 `.out` 文件
12. 标准错误写入 `cp2k.err`
13. 加载 CP2K 环境前必须覆盖原有的 `PATH` 和 `LD_LIBRARY_PATH`，不能在用户原环境后追加
14. `PATH` 固定重建为：

    ```text
    /slurm/bin:/slurm/sbin:/bin:/usr/bin:/usr/local/bin:/sbin:/usr/sbin:/usr/local/sbin:/home/liqh/soft/cp2k/latest/install/bin
    ```

15. `LD_LIBRARY_PATH` 固定重建为：

    ```text
    /slurm/lib:/lib64:/usr/lib64:/usr/local/lib64:/home/liqh/soft/cp2k/latest/install/lib
    ```

16. 完成上述环境重建后，按照以下顺序加载环境文件：
    1. CP2K：`/home/liqh/soft/cp2k/latest/install/cp2k_env`
    2. UCX：`/home/liqh/soft/ucx/1.20.1-gcc13.4/env.sh`
17. 固定设置 `OMPI_MCA_pml=ucx` 和 `OMPI_MCA_btl=^openib`
18. 使用 `mpirun -n <MPI 进程总数> cp2k.psmp <输入文件>` 启动作业
19. Slurm 成功接收作业后，按照集群通用格式追加输入目录中的 `Batch.log`

## 调用方式

```text
mycp2k.sh <input_file> [queue] [nodes]
```

示例：

```text
mycp2k.sh test.inp
mycp2k.sh test.inp community
mycp2k.sh test.inp h 2
```
