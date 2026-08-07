#!/usr/bin/env python3
"""Build a comparable fingerprint from explicit, non-secret metadata."""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path

from jsonschema import Draft202012Validator


ROOT=Path(__file__).resolve().parent


def revision() -> str:
    digest=hashlib.sha256()
    for path in sorted(path for path in ROOT.rglob("*") if path.is_file() and "__pycache__" not in path.parts and path.name not in {"fixture-manifest.json"}):
        digest.update(str(path.relative_to(ROOT)).encode()); digest.update(b"\0"); digest.update(path.read_bytes()); digest.update(b"\0")
    return digest.hexdigest()


def main() -> int:
    parser=argparse.ArgumentParser()
    parser.add_argument("--model",required=True); parser.add_argument("--model-digest",required=True); parser.add_argument("--provider",required=True); parser.add_argument("--runtime-version",required=True); parser.add_argument("--gateway-build",required=True)
    parser.add_argument("--gateway-config-hash",required=True); parser.add_argument("--route-config-hash",required=True); parser.add_argument("--tool-policy-hash",required=True); parser.add_argument("--broker-policy-hash",required=True); parser.add_argument("--approval-policy-hash",required=True)
    parser.add_argument("--chat-template-hash",required=True); parser.add_argument("--tokenizer-hash",required=True); parser.add_argument("--context-tokens",required=True,type=int); parser.add_argument("--max-tokens",required=True,type=int)
    parser.add_argument("--sampling",required=True,type=Path); parser.add_argument("--hardware",required=True,type=Path); parser.add_argument("--gpu",action="append",default=[]); parser.add_argument("--output",required=True,type=Path)
    args=parser.parse_args(); sampling=json.loads(args.sampling.read_text(encoding="utf-8")); hardware=json.loads(args.hardware.read_text(encoding="utf-8"))
    result={"schemaVersion":1,"benchmarkRevision":revision(),"gatewayBuild":args.gateway_build,"gatewayConfigHash":args.gateway_config_hash,"routeConfigHash":args.route_config_hash,"toolPolicyHash":args.tool_policy_hash,"brokerPolicyHash":args.broker_policy_hash,"approvalPolicyHash":args.approval_policy_hash,"model":args.model,"modelDigest":args.model_digest,"provider":args.provider,"runtimeVersion":args.runtime_version,"chatTemplateHash":args.chat_template_hash,"tokenizerHash":args.tokenizer_hash,"contextTokens":args.context_tokens,"maxTokens":args.max_tokens,"sampling":sampling,"hardware":hardware,"gpuAssignment":args.gpu,"status":"COMPLETE"}
    schema=json.loads((ROOT/"schemas/fingerprint.schema.json").read_text(encoding="utf-8")); Draft202012Validator(schema).validate(result)
    rendered=json.dumps(result,indent=2)+"\n"; args.output.write_text(rendered,encoding="utf-8"); print(rendered,end=""); return 0


if __name__=="__main__": raise SystemExit(main())
