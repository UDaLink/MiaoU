export class HttpError extends Error {
  constructor(
    public readonly status: number,
    public readonly code: string,
    message: string,
  ) {
    super(message);
    this.name = "HttpError";
  }
}

export function errorBody(error: unknown): { error: { code: string; message: string } } {
  if (error instanceof HttpError) {
    return { error: { code: error.code, message: error.message } };
  }
  return {
    error: {
      code: "INTERNAL_ERROR",
      message: "服务暂时不可用，请稍后重试。",
    },
  };
}
