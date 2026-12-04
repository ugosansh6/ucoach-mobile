"""Isolated CPU benchmark. Model and tokenizer are obtained separately; inputs stay local."""
import argparse
import gzip
import json
import resource
import time
from pathlib import Path

import numpy as np
import onnxruntime as ort
from tokenizers import Tokenizer


def mean_pool(values, attention):
    mask = attention[..., None]
    pooled = (values * mask).sum(axis=1) / mask.sum(axis=1)
    return pooled / np.maximum(np.linalg.norm(pooled, axis=1, keepdims=True), 1e-12)


def catalog_text(row, names):
    name = names.get(row["id"], {})
    pieces = [
        row.get("name"), row.get("display_name"), row.get("name_fr"), row.get("name_en"),
        name.get("fr"), name.get("en"), *(name.get("aliases") or []), *(row.get("aliases") or []),
        row.get("body_region"), row.get("movement_pattern"), row.get("exercise_family"), row.get("family"),
        row.get("movement_side"), row.get("equipment_note"), row.get("description"), row.get("instructions"),
    ]
    return "passage: " + ". ".join(dict.fromkeys(piece for piece in pieces if isinstance(piece, str) and piece.strip()))


def build_runner(model, tokenizer):
    start = time.perf_counter()
    options = ort.SessionOptions()
    options.intra_op_num_threads = 2
    options.inter_op_num_threads = 1
    session = ort.InferenceSession(str(model), sess_options=options, providers=["CPUExecutionProvider"])
    encoder = Tokenizer.from_file(str(tokenizer))
    encoder.enable_truncation(max_length=128)
    encoder.enable_padding(pad_id=1, pad_token="<pad>")
    input_names = {item.name for item in session.get_inputs()}
    init = time.perf_counter() - start

    def encode(values, batch_size):
        blocks, times = [], []
        for offset in range(0, len(values), batch_size):
            begin = time.perf_counter()
            tokens = encoder.encode_batch(values[offset:offset+batch_size])
            attention = np.asarray([token.attention_mask for token in tokens], dtype=np.int64)
            data = {
                "input_ids": np.asarray([token.ids for token in tokens], dtype=np.int64),
                "attention_mask": attention,
                "token_type_ids": np.zeros_like(attention),
            }
            hidden = session.run(None, {key: value for key, value in data.items() if key in input_names})[0]
            blocks.append(mean_pool(hidden, attention).astype(np.float32))
            times.append({"count": len(tokens), "ms": (time.perf_counter()-begin)*1000})
        return np.concatenate(blocks), times

    return encode, init


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--model", type=Path, required=True)
    parser.add_argument("--tokenizer", type=Path, required=True)
    parser.add_argument("--catalogue", type=Path, required=True)
    parser.add_argument("--names", type=Path, required=True)
    parser.add_argument("--corpus", type=Path, required=True, action="append")
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    with gzip.open(args.catalogue, "rt", encoding="utf-8") as file:
        snapshot = json.load(file)
    names = json.loads(args.names.read_text())
    rows = snapshot["sport"] + snapshot["dedicated"]
    assert [len(snapshot[k]) for k in ("sport", "dedicated", "equipment")] == [360, 42, 53]
    cases = [json.loads(line) for file in args.corpus for line in file.read_text().splitlines() if line]
    assert len({case["id"] for case in cases}) == len(cases)
    encode, init = build_runner(args.model, args.tokenizer)
    start = time.perf_counter()
    reference, _ = encode([catalog_text(row, names) for row in rows],12)
    index_time = time.perf_counter() - start
    queries, query_times = encode(["query: " + case["input"] for case in cases],12)
    _, single_times = encode(["query: " + case["input"] for case in cases[:32]],1)
    start = time.perf_counter()
    scores = queries @ reference.T
    search = time.perf_counter() - start
    result = {
        "catalogueIds":[row["id"] for row in rows],
        "metrics":{
            "vectors":list(reference.shape), "indexBytes":reference.nbytes,
            "modelBytes":args.model.stat().st_size, "tokenizerBytes":args.tokenizer.stat().st_size,
            "sessionInitMs":init*1000,"indexBuildMs":index_time*1000,
            "queryMsAmortized":sum(x["ms"] for x in query_times)/len(cases),
            "queryMsSingleP50":float(np.percentile([x["ms"] for x in single_times],50)),
            "queryMsSingleP95":float(np.percentile([x["ms"] for x in single_times],95)),
            "searchBatchMs":search*1000, "maxRSSKiB":resource.getrusage(resource.RUSAGE_SELF).ru_maxrss,
        },
        "cases":[[case["id"], np.round(scores[index],5).tolist()] for index,case in enumerate(cases)],
    }
    args.output.write_text(json.dumps(result,ensure_ascii=False,separators=(",",":"))+"\n")
    print(json.dumps(result["metrics"],ensure_ascii=False))


if __name__ == "__main__":
    main()
