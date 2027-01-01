-- | Pure validation and defaulting for the grammar in doc/modules/Command.md.
module Command.Semantics (validateInvocation) where

import Command.Syntax
import Command.Types

{- | Turn a parsed invocation into a command, or return a nonempty diagnostic
that does not reveal the watermark. The order of valid options is immaterial.

* Embed and verify need exactly one text and at most one plan.
* Only embed accepts a mode. An explicit fill and a repeat conflict.
  Reject duplicates even when the values agree.
* Supply fill and the image path with @.plan@ appended only for absent
  options. Preserve explicit values, including whitespace.
* Check hand-built invocations too. Reject empty paths or text, non-PNG
  destinations, nonpositive counts and options forbidden by the form.

No image size or file information is available here. Leave capacity,
path collisions and I/O to planning and execution.
-}
validateInvocation :: Invocation -> Either String Command
validateInvocation _form = error "TODO: Command.Semantics.validateInvocation"
