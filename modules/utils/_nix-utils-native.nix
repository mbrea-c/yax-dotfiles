{
  negate = value: !value;
  present = value: value != null;
  child = directory: key: directory + "/${key}";
  callFactory = params: path: import path params;
}
