export const fakeLib = {
  soqlLiteral: (value) => `'${value}'`,
  SfError: class SfError extends Error {}
};
