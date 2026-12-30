// oxlint JS plugin (alpha: https://oxc.rs/docs/guide/usage/linter/js-plugins).
// A coverage-ignore comment silently removes code from the patch coverage gate, so
// it is banned outright. Covers every spelling the v8 coverage provider honors.
const HINT = /\b(?:istanbul|c8|v8|node:coverage)\s+ignore\b/i;

export default {
  meta: { name: "boilerplate" },
  rules: {
    "no-coverage-ignore": {
      create(context) {
        return {
          Program() {
            for (const comment of context.sourceCode.getAllComments()) {
              if (HINT.test(comment.value)) {
                context.report({
                  loc: comment.loc,
                  message:
                    "Coverage-ignore comments (v8/c8/istanbul/node:coverage) are not allowed: test the code, or exclude the file in vitest.config.ts with a reason.",
                });
              }
            }
          },
        };
      },
    },
  },
};
