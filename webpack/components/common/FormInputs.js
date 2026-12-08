import React, { Fragment } from 'react';
import PropTypes from 'prop-types';
import { Tooltip } from '@patternfly/react-core';

const FieldLevelHelp = ({ content, buttonClass }) => (
  <Tooltip content={content} position="top">
    <button
      type="button"
      className={buttonClass || 'field-help'}
      aria-label="field help"
      style={{
        background: 'none',
        border: 'none',
        padding: 0,
        cursor: 'pointer',
        color: 'var(--pf-global--Color--200)',
      }}
    >
      <i className="fas fa-question-circle" />
    </button>
  </Tooltip>
);

const InputField = ({
  name,
  label,
  info,
  value,
  onChange,
  required,
  type,
  disabled,
  readOnly,
  options,
  checked,
  error,
  tooltip,
  placeholder,
}) => {
  const renderOptions = opts =>
    opts.map(option => (
      <option
        key={option.value}
        value={option.value}
        disabled={option.disabled}
      >
        {option.label}
      </option>
    ));

  let renderComponent;

  switch (type) {
    case 'textarea':
      renderComponent = (
        <textarea
          name={name}
          className="form-control"
          rows="3"
          cols="50"
          placeholder={placeholder}
          value={value}
          onChange={onChange}
        />
      );
      break;
    case 'select':
      renderComponent = (
        <select
          disabled={disabled}
          readOnly={readOnly}
          name={name}
          className="without_select2 form-control"
          value={value}
          onChange={onChange}
        >
          {renderOptions(options)}
        </select>
      );
      break;
    case 'checkbox':
      renderComponent = (
        <input
          name={name}
          type={type}
          className=""
          value={value}
          checked={checked}
          onChange={onChange}
          disabled={disabled}
          readOnly={readOnly}
        />
      );
      break;
    default:
      renderComponent = (
        <input
          name={name}
          type={type}
          className="form-control"
          placeholder={placeholder}
          value={value}
          onChange={onChange}
          disabled={disabled}
          readOnly={readOnly}
        />
      );
      break;
  }

  return (
    <div className="form-group common-textInput">
      <label className="col-md-2 control-label">
        {label}
        {required && ' *'}
        {info && (
          <FieldLevelHelp
            buttonClass="field-help"
            content={<Fragment>{info}</Fragment>}
          />
        )}
      </label>
      <div className="col-md-4">
        {tooltip ? (
          <Tooltip content={tooltip}>{renderComponent}</Tooltip>
        ) : (
          renderComponent
        )}
        {error && (
          <div style={{ color: 'red', marginTop: '0.5rem' }}>{error}</div>
        )}
      </div>
    </div>
  );
};

InputField.propTypes = {
  name: PropTypes.string,
  label: PropTypes.string,
  info: PropTypes.string,
  value: PropTypes.oneOfType([
    PropTypes.string,
    PropTypes.number,
    PropTypes.bool,
  ]),
  onChange: PropTypes.func.isRequired,
  required: PropTypes.bool,
  type: PropTypes.oneOf([
    'text',
    'number',
    'password',
    'textarea',
    'select',
    'checkbox',
  ]),
  disabled: PropTypes.bool,
  readOnly: PropTypes.bool,
  checked: PropTypes.bool,
  options: PropTypes.arrayOf(
    PropTypes.shape({
      label: PropTypes.string.isRequired,
      value: PropTypes.oneOfType([PropTypes.string, PropTypes.number])
        .isRequired,
    })
  ),
  error: PropTypes.string,
  tooltip: PropTypes.string,
  placeholder: PropTypes.string,
};

InputField.defaultProps = {
  name: '',
  label: '',
  info: undefined,
  value: '',
  required: false,
  type: 'text',
  disabled: false,
  readOnly: false,
  checked: false,
  options: [],
  error: '',
  tooltip: '',
  placeholder: '',
};

FieldLevelHelp.propTypes = {
  content: PropTypes.node.isRequired,
  buttonClass: PropTypes.string,
};

FieldLevelHelp.defaultProps = {
  buttonClass: undefined,
};
export default InputField;
