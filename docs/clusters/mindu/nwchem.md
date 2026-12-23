# NWChem

本页所有提交命令均支持将 `-h` 或 `--help` 作为第一个参数查看用法；查看帮助不会提交作业或生成文件。

提交时会在当前目录生成并保留完整的 `mynwchem-tmp`，可执行 `sbatch mynwchem-tmp` 重提相同作业；再次运行 `mynwchem.sh` 会覆盖该文件。

1. 必须提供一个存在的 NWChem 输入文件
2. 默认使用 `small` 分区；支持 `small`、`community`、`highio` 及 `s`、`c`、`h` 简写
3. 默认申请 1 个节点；节点数必须是正整数
4. 每个节点申请 32 个 MPI 进程，每个进程 1 个 CPU 核
5. 固定设置 `OMP_NUM_THREADS=1`
6. 使用 `mpirun -n <节点数×32> nwchem <输入文件>` 启动作业
7. 标准输出写入输入文件同名的 `.log` 文件，标准错误写入 `nwchem.err`
8. Slurm 成功接收作业后，以文件锁向输入文件所在目录的 `Batch.log` 追加提交记录

## 调用方式

```text
mynwchem.sh <input_file> [queue] [nodes]
```

示例：

```bash
mynwchem.sh water.nw
mynwchem.sh water.nw community
mynwchem.sh water.nw h 2
```
