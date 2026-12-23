import React from 'react';
import PropTypes from 'prop-types';
import { Button, Tooltip } from '@patternfly/react-core';
import { OutlinedQuestionCircleIcon } from '@patternfly/react-icons';
import { translate as __ } from 'foremanReact/common/I18n';

const FieldLevelHelp = ({ content, buttonClass }) => (
  <Tooltip content={content} position="top">
    <Button
      ouiaId="field-level-help"
      variant="plain"
      className={buttonClass}
      aria-label={__('Field help')}
      icon={<OutlinedQuestionCircleIcon />}
    />
  </Tooltip>
);

FieldLevelHelp.propTypes = {
  content: PropTypes.node.isRequired,
  buttonClass: PropTypes.string,
};

FieldLevelHelp.defaultProps = {
  buttonClass: 'field-help',
};

export default FieldLevelHelp;
