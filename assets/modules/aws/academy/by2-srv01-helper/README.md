# System Start-up and Recovery lab: launch and cleanup scripts

Two scripts for AWS Academy that set up the two computers for the System Start-up and Recovery lab, and remove them afterwards.

| Script | What it does |
|---|---|
| `launch-by2-lab.sh` | Creates `srv01` and `helper`, ready to use |
| `cleanup-by2-lab.sh` | Deletes everything the launch script created |

`srv01` is the server students work on. `helper` is a second computer used in Task 6, where `srv01`'s disk is moved to it.

> **Status:** tested against a simulated EC2 service, not a real AWS account. Do one trial run in AWS Academy before class.

## Before you start

- Start your AWS Academy lab session.
- Run the scripts somewhere the AWS CLI is already signed in to that account, such as AWS CloudShell or the Academy terminal.
- The scripts use the region `us-east-1` and the Academy key pair `vockey`.
- To connect by SSH, you need the matching key file, `labsuser.pem`.

## Quick start

```bash
chmod 744 launch-by2-lab.sh cleanup-by2-lab.sh
./launch-by2-lab.sh
```

When it finishes, it prints each computer's private IP address and the SSH command to connect to it.

When the lab is over:

```bash
./cleanup-by2-lab.sh
```

Type `yes` when asked. To skip the question, use `./cleanup-by2-lab.sh -y`.

**Cleanup is permanent.** Both computers and their disks are deleted, with any files on them.

## What the launch script does

1. Finds the latest Amazon Linux 2023 image.
2. Chooses one subnet for both computers. This puts them in the same Availability Zone, which Task 6 needs: a disk can only be attached to a computer in its own zone.
3. Creates the security group `al2023-min-sg`, or reuses it if it already exists, and sets its rules.
4. Launches `srv01` and `helper` as `t3.micro` instances, and sets each hostname the first time it starts.
5. Waits until they are running, then prints how to connect.

Everything it creates is tagged `Lab = startup-recovery`, so the cleanup script can find it.

### Security group rules

The group is called `al2023-min-sg`. If a group with that name already exists and was not created by this lab, the script uses it but leaves its rules alone.

| Traffic | Inbound from anywhere | Outbound to anywhere |
|---|---|---|
| SSH (TCP 22) | Yes | Yes |
| DNS (TCP and UDP 53) | Yes | Yes |
| HTTP (TCP 80) | Yes | Yes |
| HTTPS (TCP 443) | Yes | Yes |
| Anything else, including `ping` | No | No |

### Running it again

This is safe. The script reuses what exists, creates anything missing, repairs the security group rules if an earlier run was interrupted, and starts either computer if it is stopped. Public IP addresses change after a stop and start, so use the new SSH commands it prints. Private IP addresses stay the same.

During Task 6, while `srv01`'s disk is detached, the script does not try to start `srv01`. It tells you to attach the disk again first.

## What the cleanup script does

1. Finds the instances, disks and security group tagged `Lab = startup-recovery`.
2. Lists them and asks for confirmation.
3. Terminates the instances and waits until they are gone.
4. Deletes any lab disk that is left. A disk moved in Task 6 is no longer deleted automatically with its computer, so this step catches it.
5. Deletes the security group, unless something else is still using it.

It finds things by tag, so other labs are not touched.

## Choosing the subnet

The launch script normally uses a default subnet. If it reports that it cannot find one, supply your own:

```bash
SUBNET_ID=subnet-0123456789abcdef0 ./launch-by2-lab.sh
```

## Troubleshooting

| Problem | What to do |
|---|---|
| `Permission denied` when running a script | Run the `chmod` command in Quick start |
| `Unable to locate credentials` or an expired token | Start the Academy lab session again, and check the AWS CLI is signed in |
| SSH is refused or times out | Wait a minute for the computer to finish starting, then try again |
| SSH says the key file's permissions are too open | Run `chmod 400 labsuser.pem` |
| The launch script says it is not starting `srv01` | Its disk is detached (Task 6). Attach it to `srv01` again, then run the script again |
| SSH worked earlier but not now | The public IP has probably changed. Run the launch script again for the new address |
| `ping` between the two computers fails | Expected: the security group does not allow it |
| Cleanup says it is keeping a volume | It is attached to an instance outside this lab. Detach it in the EC2 console, then run cleanup again |
| Cleanup says it is keeping the security group | Something still uses it. Wait a minute and run cleanup again. If it persists, look for another instance in that group |
