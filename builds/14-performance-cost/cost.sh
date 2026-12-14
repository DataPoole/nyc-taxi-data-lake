#!/usr/bin/env bash
# Build 14: cost controls
export AWS_PROFILE=dea

# Activate the project cost allocation tag.
# In this lab account this returns AccessDeniedException: it is a linked (member) account,
# and only the management (payer) account can activate cost allocation tags.
aws ce update-cost-allocation-tags-status \
  --cost-allocation-tags-status TagKey=project,Status=Active
aws ce list-cost-allocation-tags --tag-keys project

# Budget dea-monthly ($20, monthly cost template) and Cost Explorer (group by Service)
# were set up in the Billing and Cost Management console.
