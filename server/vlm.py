"""
Step 6.19: a small vision-language model (VLM) that runs on the laptop, on the CPU.

The doctor's pipeline: question (speech to text) -> the relevant stored frames (memory.py)
-> a VLM writes a SHORT answer, based only on what the camera saw, and says "I'm not sure"
when the evidence is weak. Never "it is safe".

Model: SmolVLM (Hugging Face, Apache 2.0), small enough for a laptop CPU.
  VLM_MODEL=HuggingFaceTB/SmolVLM-256M-Instruct   (default, ~1 GB, the fastest)
  VLM_MODEL=HuggingFaceTB/SmolVLM-500M-Instruct   (better answers, about 2x slower)

Step 6.19a: tested alone on Joe's laptop: ~3.5-4.5 s per answer, short but correct facts
("Couch", "Yellow", "Yes"). The long instruction (style A) gave the best facts.
    python vlm.py photo.jpg            (compares 3 prompt styles)
Step 6.19b: used by main.py for the questions the rules cannot answer (English for now):
details ("what color is it?", "is the door open?"), questions the rules don't know, and
questions about the past (on the stored frame).
"""
import os
import re
import sys
import threading
import time

from PIL import Image

MODEL_NAME = os.environ.get("VLM_MODEL", "HuggingFaceTB/SmolVLM-256M-Instruct")
IMAGE_SIDE = 512          # one 512 px picture, not split in tiles: fast on a CPU
MAX_WORDS = 40            # a short answer (about 2 sentences)

_model = None
_processor = None
_state = "not loaded"
_busy = threading.Lock()  # one answer at a time: the CPU is shared with YOLO, depth and Whisper

INSTRUCTION = (
    "You help a blind person who is holding a phone camera. "
    "Answer the question in one or two short sentences, using only what you can see in the photo. "
    "Say where things are (left, right, in front). "
    "If you cannot see it clearly, answer exactly: I'm not sure. "
    "Never say that something is safe."
)

UNSURE = "I'm not sure."
# Words that would promise safety. The app must never say that (doctor's rule).
SAFE_WORDS = re.compile(r"\b(safe|safely|no danger|nothing dangerous|harmless|all clear)\b", re.I)


def load_model():
    """Loaded once, in the background (like memory.py): the server starts without waiting."""
    global _model, _processor, _state
    try:
        _state = "loading"
        import torch
        from transformers import AutoProcessor
        try:
            from transformers import AutoModelForImageTextToText as AutoVLM
        except ImportError:                       # older transformers
            from transformers import AutoModelForVision2Seq as AutoVLM
        processor = AutoProcessor.from_pretrained(MODEL_NAME)
        image_processor = getattr(processor, "image_processor", None)
        if image_processor is not None:
            if hasattr(image_processor, "do_image_splitting"):
                image_processor.do_image_splitting = False      # one picture = few tokens = fast
            if hasattr(image_processor, "size"):
                image_processor.size = {"longest_edge": IMAGE_SIDE}
        model = AutoVLM.from_pretrained(MODEL_NAME)
        model.eval()
        torch.set_grad_enabled(False)
        _processor, _model = processor, model
        _state = "ready"
        print(f"VLM: ready ({MODEL_NAME})")
    except Exception as e:                        # never stop the server because of the VLM
        _state = f"not available: {e}"
        print(f"VLM: not available ({e}). The rule-based answers are used instead.")


def ready() -> bool:
    return _model is not None


def status() -> dict:
    return {"model": MODEL_NAME, "state": _state}


def _clean(answer: str) -> str:
    """Short, honest, and never a promise of safety."""
    answer = " ".join((answer or "").split())
    answer = re.sub(r"^(assistant|answer)\s*:\s*", "", answer, flags=re.I)
    if not answer:
        return UNSURE
    words = answer.split()
    if len(words) > MAX_WORDS:                    # cut at the end of a sentence if possible
        short = " ".join(words[:MAX_WORDS])
        end = max(short.rfind("."), short.rfind("!"), short.rfind("?"))
        answer = short[: end + 1] if end > 20 else short + "…"
    sentences = re.split(r"(?<=[.!?])\s+", answer)
    kept = [s for s in sentences if not SAFE_WORDS.search(s)]
    if not kept:
        return UNSURE
    answer = " ".join(kept)
    if re.search(r"\b(not sure|cannot tell|can't tell|unclear|i don't know)\b", answer, re.I):
        return UNSURE
    return answer


def _prompt(question: str, seen: list, style: str) -> str:
    """Step 6.19a: small models answer better with SHORT prompts. Three styles are compared:
    A = the long instruction, B = a caption (no question), C = the question + "one full sentence"."""
    hint = (" The camera's sensors found: " + "; ".join(seen) + ".") if seen else ""
    if style == "A":
        return f"{INSTRUCTION}{hint} Question: {question.strip()}"
    if style == "B":
        return f"Describe this photo in one sentence for a blind person. Say where things are.{hint}"
    return f"{question.strip()} Answer with one full sentence, and say where things are (left, right, in front).{hint}"


# Step 6.19d: yes/no and open/closed questions. A tiny model that GENERATES an answer said "open"
# for a closed door, again and again. Now it does not write: it scores the possible answers
# (how likely "open" vs "closed" is as its next word) and says "I'm not sure" when the scores
# are close. That is the honest answer the doctor asks for when the evidence is weak.
MIN_CHOICE = 0.70     # the best answer must have at least 70% of the two scores
CHOICES = [
    (re.compile(r"\b(open|opened|closed|close|shut)\b", re.I), "Answer with one word: open or closed.",
     {"open": ["open", "Open", "opened"], "closed": ["closed", "Closed", "close", "Close", "shut"]},
     {"open": "It looks open.", "closed": "It looks closed."}),
    (re.compile(r"^\s*(is|are|does|do|can|could|has|have|was|were)\b", re.I), "Answer yes or no.",
     {"yes": ["yes", "Yes"], "no": ["no", "No"]},
     {"yes": "Yes, I think so.", "no": "No, I don't think so."}),
]


def choice_for(question: str):
    return next((c for c in CHOICES if c[0].search(question or "")), None)


def _first_tokens(words):
    """The first token of each word, with and without a space before it."""
    tokenizer = getattr(_processor, "tokenizer", _processor)
    ids = set()
    for w in words:
        for variant in (w, " " + w):
            encoded = tokenizer.encode(variant, add_special_tokens=False)
            if encoded:
                ids.add(encoded[0])
    return ids


def _choose(image, question: str, choice):
    """-> (the answer sentence, {option: share}). One forward pass, no generation: fast."""
    import torch
    _, ask, options, sentences = choice
    text = f"{question.strip()} {ask}"
    messages = [{"role": "user", "content": [{"type": "image"}, {"type": "text", "text": text}]}]
    prompt = _processor.apply_chat_template(messages, add_generation_prompt=True)
    inputs = _processor(text=prompt, images=[image], return_tensors="pt")
    with torch.inference_mode():
        logits = _model(**inputs).logits[0, -1]
    probs = torch.softmax(logits.float(), dim=-1)
    ids = {name: _first_tokens(words) for name, words in options.items()}
    shared = set.intersection(*ids.values())          # a token in both groups says nothing
    score = {name: float(sum(probs[i] for i in group - shared)) for name, group in ids.items()}
    total = sum(score.values()) or 1e-9
    share = {name: round(v / total, 3) for name, v in score.items()}
    best = max(share, key=share.get)
    print(f"VLM choice for \"{question}\": {share}")
    return (sentences[best] if share[best] >= MIN_CHOICE else UNSURE), share


def answer(photo: Image.Image, question: str, seen: list = None, wait: float = 0.0, style: str = "A"):
    """-> (answer in English, seconds), or (None, 0) when the VLM is not ready or busy.
    seen = short sentences of evidence (what YOLO/depth/OCR/memory found), given to the
    model so the answer agrees with them."""
    if _model is None:
        return None, 0.0
    if not _busy.acquire(timeout=wait):
        return None, 0.0
    try:
        start = time.perf_counter()
        import torch
        image = photo.convert("RGB")
        image.thumbnail((IMAGE_SIDE, IMAGE_SIDE))
        choice = choice_for(question)
        if choice:                                     # step 6.19d: yes/no, open/closed
            try:
                sentence, _ = _choose(image, question, choice)
                return sentence, time.perf_counter() - start
            except Exception as e:                     # never fail: write the answer instead
                print(f"VLM choice failed ({e}); writing the answer instead")
        text = _prompt(question, seen, style)
        messages = [{"role": "user", "content": [{"type": "image"}, {"type": "text", "text": text}]}]
        prompt = _processor.apply_chat_template(messages, add_generation_prompt=True)
        inputs = _processor(text=prompt, images=[image], return_tensors="pt")
        with torch.inference_mode():
            out = _model.generate(**inputs, max_new_tokens=40, do_sample=False)
        new_tokens = out[:, inputs["input_ids"].shape[1]:]
        raw = _processor.batch_decode(new_tokens, skip_special_tokens=True)[0]
        return as_sentence(_clean(raw)), time.perf_counter() - start
    finally:
        _busy.release()


# Step 6.19b: which questions go to the VLM (English).
DETAIL_WORDS = ["color", "colour", "what kind", "what type", "which kind", "made of", "wearing",
                "open", "closed", "look like", "looks like", "what is on", "what's on", "whats on",
                "on the table", "on the wall", "in my hand", "holding", "brand", "full", "empty",
                "describe in detail", "more detail",
                # step 6.20d: French and Arabic (the question is then translated by Whisper)
                "couleur", "ouvert", "ouverte", "fermé", "fermée", "ferme", "sac", "quel genre",
                "sur la table", "dans ma main", "porte-t-il", "plein", "vide",
                "لون", "اللون", "مفتوح", "مفتوحة", "مسكر", "مسكّر", "مسكرة", "مقفول", "مسدود",
                "شنطة", "كيس", "عالطاولة", "على الطاولة", "بإيدي", "فاضي", "مليان"]
QUESTION_START = ["what", "what's", "whats", "which", "who", "is", "are", "does", "do", "can",
                  "could", "how", "where", "tell me", "describe",
                  # step 6.20d: French and Arabic
                  "est-ce", "est-ce-que", "qu'est-ce", "quel", "quelle", "quels", "quelles", "où",
                  "comment", "combien", "y", "dis-moi", "décris",
                  "شو", "شو في", "هل", "وين", "في", "كم", "أي", "اي", "مين", "قلي", "خبرني"]


def wants_details(question: str) -> bool:
    """'What color is the couch?' -> the rules would only say where the couch is: ask the VLM."""
    q = f" {(question or '').lower()} "
    q = re.sub(r"[؟?!.,،]", " ", q)
    return any(f" {w}" in q or f"ال{w}" in q for w in DETAIL_WORDS)


def looks_like_question(heard: str) -> bool:
    """Voice control hears everything (people talking nearby): the VLM only answers what
    clearly is a question to the app."""
    words = (heard or "").lower().strip().split()
    return bool(words) and (words[0].strip(",.?!؟") in QUESTION_START
                            or heard.strip().endswith(("?", "؟")))


def as_sentence(text: str) -> str:
    """'yellow' -> 'Yellow.'"""
    text = (text or "").strip()
    if not text:
        return text
    text = text[0].upper() + text[1:]
    return text if text[-1] in ".!?…" else text + "."


if __name__ == "__main__":
    # python vlm.py photo.jpg                      -> 3 questions x 3 prompt styles
    # python vlm.py photo.jpg "what color is it?"   -> that question x 3 prompt styles
    if len(sys.argv) < 2:
        print('Use: python vlm.py photo.jpg ["your question"]')
        sys.exit(1)
    photo = Image.open(sys.argv[1])
    questions = [sys.argv[2]] if len(sys.argv) > 2 else [
        "What is in front of me?", "What color is it?", "Is there a bag?", "Is the door open?"]
    t0 = time.perf_counter()
    load_model()
    print(f"loading: {time.perf_counter() - t0:.1f} s")
    if not ready():
        sys.exit(1)
    answer(photo, "warm up", style="C")           # the first answer is always slower
    for question in questions:
        print(f"\nQ: {question}")
        if choice_for(question):                  # step 6.19d: scored, not written
            text, seconds = answer(photo, question)
            print(f"  scored: {seconds:.1f} s -> {text}")
            continue
        for style in ("A", "B", "C"):
            if style == "B" and question is not questions[0]:
                continue                          # B ignores the question: only once
            text, seconds = answer(photo, question, style=style)
            print(f"  {style}: {seconds:.1f} s -> {text}")
    seen = ["a couch in front, about 2 m", "a bag on the couch"]
    text, seconds = answer(photo, questions[0], seen=seen, style="C")
    print(f"\nC + sensors {seen}: {seconds:.1f} s -> {text}")
    print("raw safety test:", _clean("The path is clear and safe to walk. There is a chair on the left."))
