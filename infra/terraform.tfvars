# Stack settings. This file is in Git because the pipeline uses it too.
# No secrets or personal emails here (SES test emails come from the GitHub variable SES_TEST_RECIPIENTS).

# Find it in CloudTrail -> AssumeRoleWithWebIdentity -> userName (without the :ref/:environment part)
github_repo = "repo:Gaurav1517@145908403/ems-blue-green-aws@1476720429"

enable_interface_endpoints = true # false = "park" the stack, saves ~$1.60/day
enable_waf                 = false

# false for the first release, true after the DB user exists (README step 3)
db_ready = true
