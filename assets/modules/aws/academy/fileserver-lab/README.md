# File server lab: launch and cleanup scripts

Two scripts for AWS Academy that set up the two computers for the file server lab, and remove them afterwards.

| Script | What it does |
|---|---|
| `launch-fileserver-lab.sh` | Creates `fileserver` and `linux-pc`, ready to use |
| `cleanup-fileserver-lab.sh` | Deletes everything the launch script created |

> **Status:** tested against a simulated EC2 service, not a real AWS account. Do one trial run in AWS Academy before class.

## Before you start

- Start your AWS Academy lab session.
- Run the scripts somewhere the AWS CLI is already signed in to that account, such as AWS CloudShell or the Academy terminal.
- The scripts use the region `us-east-1` and the Academy key pair `vockey`.
- To connect by SSH, you need the matching key file, `labsuser.pem`.

## Quick start

```bash
chmod 744 launch-fileserver-lab.sh cleanup-fileserver-lab.sh
./launch-fileserver-lab.sh
```

When it finishes, it prints each computer's private IP address and the SSH command to connect to it.

When the lab is over:

```bash
./cleanup-fileserver-lab.sh
```

Type `yes` when asked. To skip the question, use `./cleanup-fileserver-lab.sh -y`.

**Cleanup is permanent.** Any files saved on the two computers are deleted with them.

## What the launch script does

It carries out steps 1 to 3 of the lab:

| Lab step | What the script does |
|---|---|
| 1. Start two instances in the same security group | Launches two Amazon Linux 2023 `t3.micro` instances named `fileserver` and `linux-pc`, in one security group and one subnet |
| 2. Let the two computers talk to each other | Adds an inbound "All traffic" rule whose source is the same security group |
| 3. Give each computer its name | Sets each hostname the first time the computer starts, and prints the private IP that `hostname -I` would show |

### Security group rules

The group is called `fileserver-lab-sg`.

| Direction | Traffic | From / to |
|---|---|---|
| Inbound | SSH (TCP port 22) | Anywhere |
| Inbound | All traffic | Only computers in this same group |
| Outbound | All traffic | Anywhere (the AWS default) |

### Running it again

This is safe. The script reuses what exists, creates anything missing, and starts either computer if it is stopped. Public IP addresses change after a stop and start, so use the new SSH commands it prints. Private IP addresses stay the same.

## What the cleanup script does

1. Finds the instances and security group tagged `Lab = fileserver-lab`.
2. Lists them and asks for confirmation.
3. Terminates the instances. Their disks are deleted with them.
4. Deletes the security group, unless something else is still using it.

It finds things by tag, so the start-up and recovery lab is not touched.

## Differences from the start-up and recovery lab scripts

These scripts are based on `launch-by2-lab.sh` and `cleanup-by2-lab.sh`, which set up `srv01` and `helper`. Both pairs are used in the same way.

| | Start-up lab scripts | These scripts | Why |
|---|---|---|---|
| Instances | `srv01`, `helper` | `fileserver`, `linux-pc` | Names used in this lab |
| `Lab` tag | `startup-recovery` | `fileserver-lab` | Each cleanup removes only its own lab |
| Security group | `al2023-min-sg` | `fileserver-lab-sg` | Changes here cannot affect other labs |
| Traffic between the two computers | Only ports 22, 53, 80 and 443 | All traffic | Needed for step 2 |
| Inbound from the internet | Ports 22, 53, 80 and 443 | Port 22 only | Steps 1 to 3 need nothing else |
| Outbound | Ports 22, 53, 80 and 443 | All traffic | See the next section |
| Disk cleanup | Separate step for leftover disks | Not needed | This lab does not move disks between instances |

### Why outbound traffic matters

The start-up lab script limits **outbound** traffic to ports 22, 53, 80 and 443. Step 2 of the lab only changes **inbound** rules. So if step 2 is done by hand in `al2023-min-sg`, `ping` and most file sharing between the two computers are still blocked on the way out.

To use that group anyway, also add an outbound rule: type **All traffic**, destination the **same security group**. A group created in the console with the default outbound rule does not have this problem.

## Options

### Let students do steps 2 and 3 themselves

Make these two changes in `launch-fileserver-lab.sh`:

1. **Step 2:** delete this line.

   ```bash
   allow_inbound --protocol all --source-group "$SG_ID"
   ```

2. **Step 3:** delete these two lines, which are one option split over two lines.

   ```bash
      --user-data "#!/bin/bash
   hostnamectl set-hostname $NAME" \
   ```

The script will still print "all traffic within the group" in its messages; ignore that, or edit the message. Don't run the unedited script first, because it does both steps.

### Choose the subnet

The script normally uses a default subnet. If it reports that it cannot find one, supply your own:

```bash
SUBNET_ID=subnet-0123456789abcdef0 ./launch-fileserver-lab.sh
```

## Troubleshooting

| Problem | What to do |
|---|---|
| `Permission denied` when running a script | Run the `chmod` command in Quick start |
| `Unable to locate credentials` or an expired token | Start the Academy lab session again, and check the AWS CLI is signed in |
| SSH is refused or times out | Wait a minute for the computer to finish starting, then try again |
| SSH says the key file's permissions are too open | Run `chmod 400 labsuser.pem` |
| SSH worked earlier but not now | The public IP has probably changed. Run the launch script again for the new address |
| Cleanup says it is keeping the security group | Something still uses it. Wait a minute and run cleanup again. If it persists, look for another instance in that group |
